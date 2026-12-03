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

const String _alreadyStarting = 'KoboldCpp is already starting.';

const Duration kKoboldProgressNotifyGap = Duration(milliseconds: 250);
const String _stopPressed = 'KoboldCpp was not started: it was stopped while it was getting ready.';

extension KoboldServiceProcess on KoboldService {
  Future<KoboldLaunchResult> _launch(String executablePath, {String? pickedModel, required int port}) async {
    final b = _storageService.backendSettings;
    final launch = resolveKoboldLaunch(
      _storageService,
      pickedModel: pickedModel,
      engineDir: path.dirname(executablePath),
    );
    if (launch.note != null) _addLog(launch.note!);
    if (launch.kcppsPath == null && (b.activeKcppsPath ?? '').isNotEmpty) {
      await b.setActiveKcppsPath(null);
    }
    if (!launch.canLaunch) {
      return KoboldLaunchResult.refused(launch.note ?? kKoboldNoModelWords);
    }
    if (_isStarting) return const KoboldLaunchResult.refused(_alreadyStarting);
    final started = await startKobold(
      executablePath,
      launch.modelPath,
      kcppsPath: launch.kcppsPath,
      mmprojPath: launch.mmprojPath,
      port: port,
      gpuLayers: b.gpuLayers,
      contextSize: b.contextSize,
      useVulkan: b.useVulkan ?? false,
      useCublas: b.useCublas ?? false,
      useMetal: b.useMetal ?? false,
      useRocm: b.useRocm ?? false,
    );
    if (!started.started) return started;
    await recordKoboldModelInUse(_storageService, launch: launch);
    return KoboldLaunchResult.started(launch.note);
  }

  Future<KoboldLaunchResult> _startKobold(
    String executablePath,
    String modelPath, {
    String? kcppsPath,
    String? mmprojPath,
    int port = 5001,
    int gpuLayers = 0,
    int contextSize = 4096,
    bool useVulkan = false,
    bool useCublas = false,
    bool useMetal = false,
    bool useRocm = false,
  }) async {
    if (_isStarting) return const KoboldLaunchResult.refused(_alreadyStarting);
    _isStarting = true;
    final generation = ++_startGeneration;
    _clearStatusWhileStopped();
    try {
      await _stopForRestart();
      final unusable = await _unusableStart(executablePath, modelPath);
      if (unusable != null) return _refuse(unusable);

      _executablePath = executablePath;

      await removeLegacyBatchOverride(path.dirname(executablePath));
      if (kcppsPath != null && isAppOwnedKcpps(kcppsPath)) {
        await _storageService.backendSettings.setActiveKcppsPath(null);
        kcppsPath = null;
      }

      try {
        freeBeforeLaunch = await readFreeMemory?.call().timeout(const Duration(seconds: 5)) ?? freeBeforeLaunch;
      } on Object catch (e) {
        _addLog('Free memory unknown before this start: $e');
      }

      final List<String> args;
      KoboldStagedRole? staged;
      try {
        args = await buildKoboldLaunchArgs(
          storage: _storageService,
          executablePath: executablePath,
          modelPath: modelPath,
          kcppsPath: kcppsPath,
          mmprojPath: mmprojPath,
          port: port,
          gpuLayers: gpuLayers,
          contextSize: contextSize,
          useVulkan: useVulkan,
          useCublas: useCublas,
          useMetal: useMetal,
          useRocm: useRocm,
          hardware: hardwareInfo?.call(),
          awaitHardware: hardwareWhenKnown == null
              ? null
              : () {
                  _modelLoadingStatus = 'Checking your graphics card...';
                  notify();
                  return hardwareWhenKnown!();
                },
          free: freeBeforeLaunch,
          onNote: _addLog,
          onStaged: (s) => staged = s,
        );
      } on KoboldPresetProblem catch (e) {
        return _refuse(e.message);
      } on Object catch (e) {
        return _refuse(
          'KoboldCpp was not started: its launch settings could '
          'not be prepared ($e).',
        );
      }
      return await _spawn(
        executablePath,
        modelPath,
        kcppsPath,
        args,
        staged,
        port: port,
        useRocm: useRocm,
        generation: generation,
      );
    } finally {
      _isStarting = false;
      notify();
    }
  }

  KoboldLaunchResult _refuse(String problem) {
    _addLog(problem);
    return KoboldLaunchResult.refused(problem);
  }

  void _clearStatusWhileStopped() {
    if (_isRunning || _process != null || _modelLoadingStatus.isEmpty) return;
    _modelLoadingStatus = '';
    notify();
  }

  Future<void> _stopForRestart() async {
    if (!_isRunning && _process == null) return;
    debugPrint('[KoboldService] startKobold called while still running — stopping first.');
    try {
      _stoppingForRestart = true;
      try {
        await stopKobold();
      } finally {
        _stoppingForRestart = false;
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    } catch (e) {
      _addLog('Could not stop the previous backend: $e');
      rethrow;
    }
  }

  Future<String?> _unusableStart(String executablePath, String modelPath) async {
    final modelProblem = await ModelFileCheck.validate(modelPath);
    if (modelProblem != null) return modelProblem;
    return KoboldBinaryVersion.tooOldProblem(await KoboldBinaryVersion.versionFor(executablePath));
  }

  Future<KoboldLaunchResult> _spawn(
    String executablePath,
    String modelPath,
    String? kcppsPath,
    List<String> args,
    KoboldStagedRole? staged, {
    required int port,
    required bool useRocm,
    required int generation,
  }) async {
    try {
      final extraEnv = useRocm ? await GpuBackendResolver.rocmEnvironment() : const <String, String>{};
      if (generation != _startGeneration) return _refuse(_stopPressed);
      _lastFailure = null;
      _replyFinished = false;
      _rocmFlashAttentionLaunch = useRocm && staged != null && _flashAttentionIn(staged.key);
      _process = await Process.start(
        executablePath,
        args,
        workingDirectory: path.dirname(executablePath),
        environment: extraEnv.isEmpty ? null : extraEnv,
        includeParentEnvironment: true,
      );
      _isRunning = true;
      _modelLoadingStatus = 'Initializing model...';
      _modelReady = false;
      _speed.loads.started();
      _loadedModelPath = modelPath.isNotEmpty ? modelPath : _storageService.backendSettings.kcppsModelPath;
      _loadedKcppsPath = kcppsPath;
      _residentKey = staged?.key;
      _idleRestart();
      _loadGeneration++;
      _residentGeneration++; // a new process reads the file as it is now
      _followLaunchContext(_loadGeneration);
      _addLog('Starting Koboldcpp (PID: ${_process!.pid})...');
      _addLog('Command: $executablePath ${args.join(' ')}');
      notify();

      _startReadinessProbe();

      final launched = _process!;
      final outLines = KoboldOutputLines();
      final errLines = KoboldOutputLines();
      _process!.stdout.transform(const Utf8Decoder(allowMalformed: true)).listen((data) {
        _addLog(data);
        _parseLoadingStatus(data);
        _ingestLiveProgress(data);
        _speed.lines.add(data);
        _storageService.backendSettings.noteKoboldOutput(data);
        _noteReplyFinished(launched, outLines.add(data));
      });

      _process!.stderr.transform(const Utf8Decoder(allowMalformed: true)).listen((data) {
        _noteReplyFinished(launched, errLines.add(data));
        var cleanData = data.trim();
        if (cleanData.isNotEmpty) {
          cleanData = cleanData.replaceAll('ERR: ', '').replaceAll('ERR:', '');
          if (cleanData != '.' && cleanData != '..' && cleanData != '...') {
            _addLog(cleanData);
            _parseLoadingStatus(cleanData);
            _ingestLiveProgress(cleanData);
          }
        }
      });

      launched.exitCode.then((code) {
        _addLog('Process exited with code $code');
        if (!identical(_process, launched)) {
          notify();
          return;
        }
        final wasReady = _modelReady;
        _isRunning = false;
        _process = null;
        _residentKey = null;
        _loadGeneration++;
        _idleStop(); // as a stop does: nothing to unload or load back

        if (code == 2) {
          _addLog(ModelFileCheck.explainExitCode2(modelPath));
        }
        _noteExit(code, launched, wasReady: wasReady, executablePath: executablePath, port: port);
        notify();
      });
      return const KoboldLaunchResult.started();
    } catch (e, stack) {
      debugPrint(
        '[KoboldService] start failed: $e (program present: '
        '${File(executablePath).existsSync()})\n$stack',
      );
      _addLog('Failed to start process: $e');
      _isRunning = false;
      return KoboldLaunchResult.refused(
        'KoboldCpp could not be started: its program could not be run '
        '(${e is ProcessException ? e.message : e}).',
      );
    }
  }

  static final RegExp _progressLinePattern = RegExp(
    r'^(Generating \(|Processing Prompt(?: \[BATCH\])? \()',
    caseSensitive: false,
  );

  void _noteReplyFinished(Process from, List<String> lines) {
    if (identical(from, _process) && lines.any(koboldReplyFinishedIn)) {
      _replyFinished = true;
    }
  }

  void _addLog(String data) {
    if (data.trim().isEmpty) return;

    final rawLines = data.split(RegExp(r'\r\n|\r|\n'));
    bool appended = false;
    bool overwrote = false;

    for (final rawLine in rawLines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      toolCrashGuard.observe(line);

      final isProgress = _progressLinePattern.hasMatch(line);

      if (isProgress && _logs.isNotEmpty) {
        final lastEntry = _logs.last;
        if (_progressLinePattern.hasMatch(lastEntry)) {
          _logs.last = line;
          overwrote = true;
          continue;
        }
      }

      _logs.add(line);
      if (!isProgress) _writeToLogFile(line + '\n');
      if (_logs.length > 1000) _logs.removeAt(0);
      appended = true;
    }

    if (appended) {
      _progressNotify?.cancel();
      _progressNotify = null;
      notify();
    } else if (overwrote) {
      _notifyProgressSoon();
    }
  }

  void _notifyProgressSoon() {
    _progressNotify ??= Timer(kKoboldProgressNotifyGap, () {
      _progressNotify = null;
      notify();
    });
  }

  @visibleForTesting
  void debugConsoleSaid(String output) => _addLog(output);

  Future<void> _stopKobold() async {
    _systemRole.forget();
    _idleStop();
    final process = _process;
    if (process == null) {
      if (_isStarting && !_stoppingForRestart) {
        _startGeneration++;
        _modelLoadingStatus = '';
        notify();
      } else if (!_isStarting) {
        _clearStatusWhileStopped();
      }
      return;
    }
    _stoppingProcess = process;
    _addLog('Stopping Backend (PID: ${process.pid})...');
    await terminateKoboldTree(process, executablePath: _executablePath, log: _addLog);
    _process = null;
    _isRunning = false;
    _modelLoadingStatus = '';
    _modelReady = false;
    _loadedModelPath = null;
    _loadedKcppsPath = null;
    _residentKey = null;
    _loadGeneration++;
    _stopReadinessProbe();
    _progressNotify?.cancel();
    _progressNotify = null;
    notify();
  }
}
