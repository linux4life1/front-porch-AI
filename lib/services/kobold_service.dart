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

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/gpu_backend_resolver.dart';
import 'package:front_porch_ai/services/kobold/kobold.dart';
import 'package:front_porch_ai/services/kobold_admin_swap.dart';
import 'package:front_porch_ai/services/kobold_launch_args.dart';
import 'package:front_porch_ai/services/kobold_process_control.dart';
import 'package:front_porch_ai/services/kobold_system_role.dart';
import 'package:front_porch_ai/services/kobold_tool_crash_guard.dart';
import 'package:front_porch_ai/services/live_gen_progress.dart';
import 'package:front_porch_ai/services/model_file_check.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/openai_chat_stream.dart';
import 'package:front_porch_ai/services/system_role_probe.dart';
import 'package:front_porch_ai/services/worker_gpu_swap.dart';
import 'package:front_porch_ai/utils/utils.dart';
import 'package:path/path.dart' as path;

part 'kobold_service_admin.dart';
part 'kobold_service_exit.dart';
part 'kobold_service_idle.dart';
part 'kobold_service_keeper.dart';
part 'kobold_service_process.dart';
part 'kobold_service_requests.dart';
part 'kobold_service_speed.dart';

class KoboldService extends ChangeNotifier
    with WidgetsBindingObserver
    implements LLMService {
  final StorageService _storageService;

  final KoboldSystemRole _systemRole;

  Process? _process;
  bool _isRunning = false;
  bool _isStarting = false;

  int _startGeneration = 0;

  bool _stoppingForRestart = false;

  KoboldFailure? get lastFailure => _lastFailure;
  KoboldFailure? _lastFailure;
  Process? _stoppingProcess;
  bool _rocmFlashAttentionLaunch = false;

  bool _replyFinished = false;
  final List<String> _logs = [];
  String _modelLoadingStatus = '';
  bool _modelReady = false;
  String? _loadedModelPath;
  String? _loadedKcppsPath;
  String? _engineVersion;

  String? get engineVersion => _engineVersion;

  int _loadGeneration = 0;

  int _residentGeneration = 0;

  String? _executablePath;

  HardwareInfo? Function()? hardwareInfo;

  Future<HardwareInfo?> Function()? hardwareWhenKnown;

  Future<FreeMemoryMb?> Function()? readFreeMemory;

  FreeMemoryMb? freeBeforeLaunch;
  Timer? _readinessProbe;

  final LiveGenProgress liveProgress = LiveGenProgress();
  DateTime _lastLiveNotify = DateTime.fromMillisecondsSinceEpoch(0);

  Timer? _progressNotify;

  bool get isRunning => _isRunning;
  bool get isStarting => _isStarting;
  List<String> get logs => List.unmodifiable(_logs);

  String get modelLoadingStatus => _modelLoadingStatus;
  bool get modelReady => _modelReady;

  int get loadGeneration => _loadGeneration;

  int get residentGeneration => _residentGeneration;

  String? _residentKey;

  String? get loadedModelPath => _loadedModelPath;

  String? get loadedKcppsPath => _loadedKcppsPath;

  final KoboldAdminSwapLock adminSwapLock = KoboldAdminSwapLock();

  void _ingestLiveProgress(String data) {
    if (!liveProgress.ingest(data)) return;
    final now = DateTime.now();
    if (now.difference(_lastLiveNotify).inMilliseconds >= 150) {
      _lastLiveNotify = now;
      notifyListeners();
    }
  }

  String _baseUrl = 'http://$kKoboldHost:5001';
  String get baseUrl => _baseUrl;

  int get port {
    final url = Uri.tryParse(_baseUrl);
    return url != null && url.hasPort ? url.port : 5001;
  }

  Future<void> _armedProbe = Future<void>.value();

  @override
  bool get isReady => _isRunning && (_modelReady || _idle.unloaded != null);

  bool get isProcessRunning => _isRunning;
  @override
  String get backendName => 'KoboldCPP';

  KoboldService(this._storageService, {SystemRoleProbe? systemRoleProbe})
    : _systemRole = KoboldSystemRole(probe: systemRoleProbe) {
    _purgeLogs();
    WidgetsBinding.instance.addObserver(this);
    reconnectIfAlive();
  }

  Future<void> reconnectIfAlive() async {
    if (_isRunning) return; // Already known-good — skip.
    final client = http.Client();
    try {
      final uri = Uri.parse('$_baseUrl/api/extra/version');
      final response = await client
          .get(uri)
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        if (_process != null) {
          debugPrint(
            '[KoboldService] Reconnected to existing KoboldCPP instance.',
          );
          _isRunning = true;
          _markModelReady();
          await _syncVersionFromResponse(response);
        } else {
          await _storageService.initialized;
          final backendType = _storageService.backendSettings.backendType;
          if (backendType == 'openRouter' || backendType == 'omlx') {
            debugPrint(
              '[KoboldService] KoboldCPP is answering on $_baseUrl but the '
              'selected backend is $backendType — leaving it alone.',
            );
            return;
          }
          debugPrint(
            '[KoboldService] Found orphaned KoboldCPP on $_baseUrl — killing it.',
          );
          await killOrphanedKoboldProcesses(
            _addLog,
            binDir: _storageService.binDir.path,
          );
        }
      }
    } catch (_) {
      /* no-op */
    } finally {
      client.close();
    }
  }

  @override
  void dispose() {
    _progressNotify?.cancel();
    _stopReadinessProbe();
    _idleStop();
    WidgetsBinding.instance.removeObserver(this);
    stopKobold();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) {
      stopKobold();
    }
  }

  KoboldToolCrashGuard get toolCrashGuard => _requests.toolCrashGuard;

  String get toolConfigurationKey =>
      '$_baseUrl|${_executablePath ?? ''}|${_residentKey ?? requestModel}';

  void setBaseUrl(String url) {
    final previousUrl = _baseUrl;
    String cleanUrl = url.replaceAll('localhost', '127.0.0.1');
    if (cleanUrl.endsWith('/')) {
      _baseUrl = cleanUrl.substring(0, cleanUrl.length - 1);
    } else {
      _baseUrl = cleanUrl;
    }
    if (previousUrl != _baseUrl) toolCrashGuard.clear();
    notifyListeners();
  }

  void notify() {
    if (hasListeners) notifyListeners();
  }

  File get _logFile => File(
    path.join(_storageService.rootPath!, 'characters', 'session_log.txt'),
  );

  void _purgeLogs() {
    try {
      if (_storageService.rootPath != null && _logFile.existsSync()) {
        _logFile.deleteSync();
      }
    } catch (e) {
      print('Error purging logs: $e');
    }
  }

  void _writeToLogFile(String data) {
    try {
      if (_storageService.rootPath != null) {
        _logFile.writeAsStringSync(data, mode: FileMode.append);
      }
    } catch (e) {
      /* no-op */
    }
  }

  @override
  Future<LlmToolResponse?> generateWithTools(
    GenerationParams params,
    List<Map<String, dynamic>> tools,
  ) => _generateWithTools(params, tools);

  @override
  Stream<String> generateStream(GenerationParams params) =>
      _generateStream(params);

  @override
  void abortGeneration() => _abortGeneration();

  @override
  bool dropStoppedReplies() => _dropStoppedReplies();

  void forgetChat(String chat) => _forgetChat(chat);

  void openChat(String? chat) => _openChat(chat);

  /// Null while capabilities are not yet known or the keeper is disabled.
  int? get povCacheCapacity => _requests.keeper?.capacity;

  Future<KoboldSpeed?> timeTurn(int round) => _timeTurn(round);

  Future<void Function()> holdForSpeedTest() => _holdForSpeedTest();

  Future<void> ensureServerIdle() async {
    if (!_isRunning) return;
    try {
      final client = http.Client();
      try {
        await client
            .post(
              Uri.parse('$_baseUrl/api/extra/abort'),
              headers: {'Content-Type': 'application/json'},
            )
            .timeout(const Duration(seconds: 30));
      } finally {
        client.close();
      }
    } catch (_) {
      /* no-op */
    }
  }

  Future<void> waitForIdle() => _waitForIdle();

  void _postAbort() {
    ensureServerIdle().catchError((_) {});
  }

  Future<KoboldLaunchResult> launch(
    String executablePath, {
    String? pickedModel,
    int port = 5001,
  }) => _launch(executablePath, pickedModel: pickedModel, port: port);

  Future<KoboldLaunchResult> startKobold(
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
  }) => _startKobold(
    executablePath,
    modelPath,
    kcppsPath: kcppsPath,
    mmprojPath: mmprojPath,
    port: port,
    gpuLayers: gpuLayers,
    contextSize: contextSize,
    useVulkan: useVulkan,
    useCublas: useCublas,
    useMetal: useMetal,
    useRocm: useRocm,
  );

  Future<void> stopKobold() => _stopKobold();
}
