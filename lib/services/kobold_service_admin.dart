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

extension KoboldServiceAdmin on KoboldService {
  static final RegExp _readyPattern = RegExp(
    r'(please connect|server listen|starting server|ready to)',
    caseSensitive: false,
  );
  static final RegExp _loadModelPattern = RegExp(
    r'loading (the )?model',
    caseSensitive: false,
  );
  static final RegExp _loadFilePattern = RegExp(
    r'loading (hf|gguf|safetensors|model file)',
    caseSensitive: false,
  );
  static final RegExp _mappingPattern = RegExp(
    r'(mapping model|ggml_backend|allocat)',
    caseSensitive: false,
  );
  static final RegExp _warmupPattern = RegExp(
    r'warm(ing)? up',
    caseSensitive: false,
  );

  void _markModelReady() {
    _modelLoadingStatus = '';
    _modelReady = true;
    _stopReadinessProbe();
    _idleTouch();
    _speed.loads.ready(requestModel);
    _armedProbe = _systemRole.arm(
      baseUrl: _baseUrl,
      backendName: backendName,
      storage: _storageService,
      modelPath: requestModel,
      runExclusive: _runSerialized,
      log: _addLog,
    );
    if ((_residentKey ?? '').isNotEmpty) _residentGeneration++;
    notify();
  }

  @visibleForTesting
  Future<void> debugMarkModelReady() {
    _markModelReady();
    return _armedProbe;
  }

  void markModelNotReady() => _clearReady('Unloading model...');

  void markModelLoading(String status) {
    _idle
      ..unloaded = null
      ..failed = null;
    _clearReady(status);
    _speed.loads.started();
  }

  void _clearReady(String status) {
    _stopReadinessProbe();
    _idleTouch();
    _modelReady = false;
    _loadedModelPath = null;
    _residentKey = null;
    _loadGeneration++;
    _modelLoadingStatus = status;
    notify();
  }

  void noteAdminLoadedPair({String? modelPath, String? kcppsPath}) {
    final model = modelPath?.trim() ?? '';
    _loadGeneration++;
    if (model.isNotEmpty) _loadedModelPath = model;
    if (kcppsPath != null) {
      final kcpps = kcppsPath.trim();
      _loadedKcppsPath = kcpps.isEmpty ? null : kcpps;
    }
  }

  bool isResident(String key) => _modelReady && _residentKey == key;

  String? get answeringModelPath {
    if (!_isRunning) return null;
    final unloaded = _idle.unloaded;
    if (unloaded != null) return unloaded.model;
    if (!_modelReady || (_residentKey ?? '').isEmpty) return null;
    return _loadedModelPath;
  }

  void noteResident(String key) {
    final changed = _residentKey != key;
    _residentKey = key;
    if (key.isNotEmpty && _modelReady) _residentGeneration++;
    _idleTouch();
    final loadedBack = _idle.unloaded != null;
    _idle.unloaded = null;
    if (loadedBack || changed) notify();
  }

  String? get requestModel =>
      _loadedModelPath ?? _storageService.backendSettings.lastUsedModelPath;

  void forgetAdminLoadedPair() {
    _loadedModelPath = null;
    _loadedKcppsPath = null;
    _loadGeneration++;
  }

  void noteReloadFailed(String message) {
    _addLog(message);
    showSwapStep(message);
  }

  void _followLaunchContext(int generation) {
    late final VoidCallback check;
    check = () {
      if (generation != _loadGeneration || !_isRunning) {
        removeListener(check);
      } else if (_modelReady) {
        removeListener(check);
        unawaited(_readLaunchContext(generation));
      }
    };
    addListener(check);
  }

  Future<void> _readLaunchContext(int generation) async {
    final context = await koboldEngineContext(_baseUrl);
    if (context != null && generation == _loadGeneration) {
      _storageService.backendSettings.setEngineContextSize(context);
    }
  }

  void showSwapStep(String step) {
    _modelLoadingStatus = step;
    notify();
  }

  Future<void> waitForSwap({required Duration timeout, DateTime? since}) async {
    await waitForKoboldReload(
      uptime: () => koboldEngineUptime(_baseUrl),
      ready: () => probeKoboldGenerationReady(baseUrl: _baseUrl),
      timeout: timeout,
      since: since,
    );
    if (!_modelReady) _markModelReady();
  }

  Future<void> waitForUnload({DateTime? since}) => waitForKoboldReload(
    uptime: () => koboldEngineUptime(_baseUrl),
    ready: () async => await koboldEngineModel(_baseUrl) == 'inactive',
    timeout: const Duration(seconds: 60),
    since: since,
  );

  Future<void> waitUntilReadyAfterSwap({
    required int attempts,
    Duration delay = const Duration(milliseconds: 250),
  }) async {
    final n = attempts < 1 ? 1 : attempts;
    for (var i = 0; i < n; i++) {
      final ready = await probeKoboldGenerationReady(baseUrl: _baseUrl);
      if (ready) {
        if (!_modelReady) _markModelReady();
        return;
      }
      if (i < n - 1 && delay > Duration.zero) {
        await Future<void>.delayed(delay);
      }
    }
    throw StateError('Kobold was not generation-ready after GPU swap restore');
  }

  @visibleForTesting
  void debugMarkProcessRunning() {
    _isRunning = true;
  }

  @visibleForTesting
  String get systemRoleIdentity => _systemRole.identity;

  void _startReadinessProbe() {
    _stopReadinessProbe(); // Cancel any prior timer.
    _readinessProbe = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _probeVersion(),
    );
  }

  void _stopReadinessProbe() {
    _readinessProbe?.cancel();
    _readinessProbe = null;
  }

  Future<void> _probeVersion() async {
    final engine = _process;
    if (_modelReady || engine == null) {
      _stopReadinessProbe();
      return;
    }
    final client = http.Client();
    try {
      final uri = Uri.parse('$_baseUrl/api/extra/version');
      final response = await client
          .get(uri)
          .timeout(const Duration(seconds: 3));
      if (response.statusCode == 200) {
        if (!identical(_process, engine)) return;
        debugPrint('[KoboldService] Readiness probe: 200 OK — model ready.');
        _markModelReady();
        await _syncVersionFromResponse(response);
      }
    } catch (_) {
      /* no-op */
    } finally {
      client.close();
    }
  }

  void _parseLoadingStatus(String data) {
    if (_idle.unloaded != null) return;
    if (_readyPattern.hasMatch(data)) {
      _markModelReady();
      return;
    }

    if (!_modelReady) {
      if (_loadModelPattern.hasMatch(data)) {
        _modelLoadingStatus = 'Loading model into device memory...';
        notify();
      } else if (_loadFilePattern.hasMatch(data)) {
        _modelLoadingStatus = 'Loading model file...';
        notify();
      } else if (_mappingPattern.hasMatch(data)) {
        _modelLoadingStatus = 'Mapping model to memory...';
        notify();
      } else if (_warmupPattern.hasMatch(data)) {
        _modelLoadingStatus = 'Warming up model...';
        notify();
      }
    }
  }

  Future<void> _syncVersionFromResponse(http.Response response) async {
    if (_executablePath == null) return;
    try {
      final v = jsonDecode(response.body)['version'] as String?;
      if (v != null && v.isNotEmpty) {
        _engineVersion = v;
        await KoboldBinaryVersion.write(
          path.dirname(_executablePath!),
          version: v,
          size: File(_executablePath!).lengthSync(),
        );
      }
    } catch (_) {
      /* no-op */
    }
  }

  Future<Map<String, dynamic>?> fetchPerf() async {
    final client = http.Client();
    try {
      final uri = Uri.parse('$_baseUrl/api/extra/perf');
      final response = await client
          .get(uri)
          .timeout(const Duration(seconds: 2));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
    } catch (_) {
      /* no-op */
    } finally {
      client.close();
    }
    return null;
  }

  Future<int> countTokens(String text) async {
    if (text.isEmpty) return 0;
    try {
      await _idleRequestStart();
      final uri = Uri.parse('$_baseUrl/api/extra/tokencount');
      final client = http.Client();
      try {
        final response = await client
            .post(
              uri,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'prompt': text}),
            )
            .timeout(const Duration(seconds: 5));
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          return (data['value'] as num?)?.toInt() ?? (text.length / 4).ceil();
        }
      } finally {
        client.close();
      }
    } on Object catch (e) {
      debugPrint('[Kobold] token count falls back to an estimate: $e');
    } finally {
      _idleRequestEnd();
    }
    return (text.length / 4).ceil();
  }
}
