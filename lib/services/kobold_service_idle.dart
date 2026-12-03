// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Front Porch AI is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

part of 'kobold_service.dart';

typedef _IdleRestore = ({String file, String? model, String? kcpps});

class _IdleState {
  Timer? ticker;
  DateTime lastActivity = DateTime.now();
  int inFlight = 0;

  int minutes = 0;

  Duration? after;
  _IdleRestore? unloaded;
  Future<void>? unloading;
  Future<void>? waking;

  ({DateTime at, String words})? failed;
}

final Expando<_IdleState> _idleStates = Expando('fpai.koboldIdle');

enum KoboldPhase { stopped, starting, loading, unloaded, ready }

extension KoboldServiceIdle on KoboldService {
  _IdleState get _idle => _idleStates[this] ??= _IdleState();

  KoboldPhase get phase {
    if (!isRunning) {
      return isStarting ? KoboldPhase.starting : KoboldPhase.stopped;
    }
    final i = _idle;
    if (i.unloaded != null && i.waking == null) return KoboldPhase.unloaded;
    if (isReady && i.unloaded == null) return KoboldPhase.ready;
    return isStarting ? KoboldPhase.starting : KoboldPhase.loading;
  }

  @visibleForTesting
  set debugIdleUnloadAfter(Duration? after) => _idle.after = after;

  @visibleForTesting
  void debugStartIdleClock({Process? startedByApp}) {
    if (startedByApp != null) {
      _process = startedByApp;
      _isRunning = true;
    }
    _idleRestart();
  }

  Future<T> keepLoadedFor<T>(Future<T> Function() work) async {
    _keeper.outsideStart();
    try {
      await _idleRequestStart();
      return await work();
    } finally {
      _idleRequestEnd();
      _keeper.outsideEnd();
    }
  }

  void _idleTouch() => _idle.lastActivity = DateTime.now();

  void _idleRestart() {
    final i = _idle;
    i.ticker?.cancel();
    i
      ..unloaded = null
      ..failed = null
      ..minutes = _storageService.backendSettings.idleUnloadMinutes;
    _idleTouch();
    final after = i.after;
    i.ticker = Timer.periodic(
      after == null
          ? const Duration(seconds: 30)
          : Duration(milliseconds: (after.inMilliseconds ~/ 4).clamp(10, 30000)),
      (_) => _idleTick(),
    );
  }

  void _idleStop() {
    _idle.ticker?.cancel();
    _idle
      ..ticker = null
      ..unloaded = null;
  }

  void _idleTick() {
    final i = _idle;
    final minutes = _storageService.backendSettings.idleUnloadMinutes;
    if (minutes != i.minutes) {
      i.minutes = minutes;
      _idleTouch();
    } else if (i.unloading == null && !adminSwapLock.busy && _idleDue) {
      i.unloading = _idleUnload(minutes).whenComplete(() => i.unloading = null);
    }
  }

  bool get _idleDue {
    final i = _idle;
    return i.minutes > 0 &&
        _process != null &&
        _isRunning &&
        !_isStarting &&
        _modelReady &&
        i.inFlight == 0 &&
        i.unloaded == null &&
        i.waking == null &&
        DateTime.now().difference(i.lastActivity) >= (i.after ?? Duration(minutes: i.minutes));
  }

  Future<void> _idleUnload(int minutes) async {
    try {
      final perf = await fetchPerf();
      final queue = perf?['queue'];
      if (perf == null || perf['idle'] == 0 || (queue is num && queue > 0)) {
        return _idleTouch();
      }
      await adminSwapLock.enqueue(() async {
        final restore = await _idleRestorePoint();
        if (!_idleDue) return;
        final asked = DateTime.now();
        await koboldAdminRetry(_idleAdmin.unload);
        _idle.unloaded = restore;
        final words = koboldIdleUnloadedWords(minutes);
        _addLog(words);
        _clearReady(words);
        try {
          await waitForUnload(since: asked);
        } on KoboldSwapTimeout catch (e) {
          _addLog('KoboldCpp has not confirmed the unload: $e');
        }
      });
    } on Object catch (e) {
      _addLog('The model could not be unloaded to free graphics memory: $e');
      _idleTouch();
    }
  }

  HttpGpuSwapHost get _idleAdmin => HttpGpuSwapHost(kind: LocalSwapKind.koboldProcess, apiUrl: _baseUrl, modelId: '');

  Future<_IdleRestore> _idleRestorePoint() async {
    final key = _residentKey ?? '';
    var file = kStagedChatConfig;
    if (key.isNotEmpty && await _idleStaged(file) != key) {
      try {
        final dir = Directory(koboldAdminDirFor(_storageService));
        await for (final entry in dir.list()) {
          final name = path.basename(entry.path);
          if (name.startsWith(kStagedConfigPrefix) && name.endsWith('.kcpps') && await _idleStaged(name) == key) {
            file = name;
            break;
          }
        }
      } on FileSystemException catch (e) {
        debugPrint('[Kobold] staged configs could not be listed: $e');
      }
    }
    return (file: file, model: _loadedModelPath, kcpps: _loadedKcppsPath);
  }

  Future<String?> _idleStaged(String name) async {
    final file = File(path.join(koboldAdminDirFor(_storageService), name));
    try {
      return await file.readAsString();
    } on FileSystemException catch (e) {
      debugPrint('[Kobold] ${file.path} could not be read: $e');
      return null;
    }
  }

  Future<void> _idleRequestStart() async {
    final i = _idle;
    i.inFlight++;
    _idleTouch();
    final unloading = i.unloading;
    if (unloading != null) await unloading;
    if (i.unloaded == null) return;
    if (_process == null || !_isRunning) {
      i.unloaded = null; // the engine is gone: nothing to load back
      return;
    }
    final failed = i.failed;
    if (failed != null && DateTime.now().difference(failed.at) < const Duration(seconds: 30)) {
      throw LlmToolTransportException(failed.words);
    }
    var wake = i.waking;
    if (wake == null) {
      late final Future<void> mine;
      mine = _idleWake().whenComplete(() {
        if (identical(i.waking, mine)) i.waking = null;
      });
      wake = i.waking = mine;
    }
    await wake;
  }

  void _idleRequestEnd() {
    _idle.inFlight--;
    _idleTouch();
  }

  Future<void> _idleWake() => adminSwapLock.enqueue(() async {
    final i = _idle;
    final r = i.unloaded;
    if (r == null) return; // a swap loaded a model meanwhile
    final model = r.model ?? '';
    final name = model.isEmpty ? null : path.basename(model);
    final words = koboldIdleWakeFailedWords(name ?? 'The model');
    showSwapStep(koboldIdleLoadingWords(name ?? 'the model'));
    _addLog('Loading ${r.file} again; it was unloaded for being idle.');
    final key = await _idleStaged(r.file);
    final expected = _idleExpectedModel(key);
    if (expected != null &&
        koboldModelNameMatches(await koboldEngineModel(_baseUrl), expected) &&
        await probeKoboldGenerationReady(baseUrl: _baseUrl)) {
      _markModelReady();
      noteResident(key ?? '');
      i.failed = null;
      return;
    }
    final asked = DateTime.now();
    try {
      await koboldAdminRetry(() => _idleAdmin.reloadConfig(filename: r.file));
      noteAdminLoadedPair(modelPath: model, kcppsPath: r.kcpps ?? '');
      await waitForSwap(timeout: koboldLoadTimeout(await _idleSize(model)), since: asked);
    } on Object catch (e) {
      forgetAdminLoadedPair();
      _addLog('$words ($e)');
      i
        ..failed = (at: DateTime.now(), words: words)
        ..waking = null;
      _clearReady(words);
      throw LlmToolTransportException(words);
    }
    final engine = expected == null ? null : await koboldEngineModel(_baseUrl);
    if (expected != null && !koboldModelNameMatches(engine, expected)) {
      forgetAdminLoadedPair();
      i
        ..failed = (at: DateTime.now(), words: words)
        ..waking = null;
      _clearReady(words);
      _addLog('$words KoboldCpp runs ${engine ?? 'no model'} instead.');
      throw LlmToolTransportException(words);
    }
    noteResident(key ?? '');
    i.failed = null;
  });

  String? _idleExpectedModel(String? config) {
    if (config == null) return null;
    try {
      final map = jsonDecode(config);
      return map is Map<String, dynamic> ? koboldExpectedModelName(map) : null;
    } on FormatException catch (e) {
      debugPrint('[Kobold] staged config is not JSON: $e');
      return null;
    }
  }

  Future<int> _idleSize(String model) async {
    if (model.isEmpty) return 0;
    try {
      return await File(model).length();
    } on FileSystemException catch (e) {
      debugPrint('[Kobold] $model could not be measured: $e');
      return 0;
    }
  }
}
