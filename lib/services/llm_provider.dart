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

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/backend_manager.dart';
import 'package:front_porch_ai/services/capability/capability.dart';
import 'package:front_porch_ai/services/live_gen_progress.dart';
import 'package:front_porch_ai/services/llm_provider/llm_provider.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/open_router/open_router.dart';
import 'package:front_porch_ai/services/kobold/kobold.dart';
import 'package:front_porch_ai/services/kobold_service.dart';
import 'package:front_porch_ai/services/open_router_service.dart';
import 'package:front_porch_ai/services/remote_reachability.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/worker_backend.dart';
import 'package:front_porch_ai/services/worker_gpu_swap.dart';
import 'package:front_porch_ai/services/xai/xai.dart';

export 'package:front_porch_ai/services/llm_provider/llm_provider.dart'
    show BackendType, LLMProviderLaneApi, LaneHost, SamplerKnob, kKoboldChatRole, kKoboldTrialRole, kKoboldWorkerRole, remoteProviderLabel, samplerKnobsFor;

class LLMProvider extends ChangeNotifier {
  final KoboldService _koboldService;
  final OpenRouterService _openRouterService;
  final StorageService _storageService;
  final BackendManager _backendManager;

  BackendType _activeBackend = BackendType.kobold;

  late final SuperGrokAuth superGrok = SuperGrokAuth.inPrefs(
    () => _storageService.backendSettings.prefs,
    _storageService.backendSettings.k('xai_supergrok_session'),
  );

  late final WorkerLaneConfig _worker = WorkerLaneConfig(storage: _storageService, kobold: _koboldService);

  late final LiveStatusSources _live = LiveStatusSources(isGenerationActive: () => isGenerationActive?.call() ?? false);

  late final ManagedKoboldLauncher _launcher = ManagedKoboldLauncher(
    kobold: _koboldService,
    storage: _storageService,
    backendManager: _backendManager,
    anyProcessRunning: () => hasAnyManagedProcessRunning,
    workerRefusedDualLocal: () => workerRefusedDualLocal,
    onChanged: _onServiceChanged,
  );

  late final LaneHostFactory _hosts = LaneHostFactory(
    kobold: _koboldService,
    storage: _storageService,
    backendManager: _backendManager,
    ensureKobold: _launcher.ensure,
  );

  late final WorkerLaneSwap _lane = WorkerLaneSwap(
    pairSupported: () => workerConfigured && savedPairSupportsGpuSwap(_storageService),
    build: _hosts.workerOccupancy,
  );

  late final KoboldChatReload _reload = KoboldChatReload(kobold: _koboldService, storage: _storageService, hosts: _hosts, ensureKobold: _launcher.ensure);

  late final StoryLaneHosts _storyLanes = StoryLaneHosts(
    kobold: _koboldService,
    storage: _storageService,
    hosts: _hosts,
    koboldLaunchPath: _launcher.effectiveLaunchPath,
  );

  late final LlmProviderParts _parts;

  LLMService? _workerOverride;

  bool Function()? isGenerationActive;

  LiveGenProgress? get activeLiveProgress => _live.progressFor(_activeBackend, kobold: _koboldService.liveProgress);

  void _syncLiveStatusSources() => _live.sync(
    active: _activeBackend,
    runOmlx: shouldRunOmlxPoller(
      mouthType: _storageService.backendSettings.backendType,
      workerType: _storageService.workerBackendType,
      pairAllowed: !workerRefusedDualLocal,
    ),
    mouthUrl: _openRouterService.apiUrl,
    workerUrl: _storageService.workerRemoteApiUrl,
  );

  BackendType get activeBackend => _activeBackend;
  LLMService get activeService {
    switch (_activeBackend) {
      case BackendType.kobold:
        return _koboldService;
      case BackendType.openRouter:
      case BackendType.omlx:
        return _openRouterService;
    }
  }

  BackendType? get workerBackend => workerBackendTypeFrom(_storageService.workerBackendType);

  bool get workerConfigured => !workerBackendIsOff(_storageService.workerBackendType);

  bool get workerRefusedDualLocal =>
      workerConfigured &&
      !workerPairAllowed(
        mouthType: _storageService.backendSettings.backendType,
        mouthUrl: _storageService.backendSettings.remoteApiUrl,
        workerType: _storageService.workerBackendType,
        workerUrl: _storageService.workerRemoteApiUrl,
        gpuSwapAvailable: workerGpuSwapAvailable,
      );

  LLMService? get workerService {
    if (!workerConfigured || workerRefusedDualLocal) return null;
    return _workerOverride ??
        switch (workerBackend) {
          BackendType.kobold => _koboldService,
          BackendType.openRouter || BackendType.omlx => _worker.remote,
          null => null,
        };
  }

  LLMService get sideLaneService => workerService ?? activeService;

  bool get sideLaneIsKobold => sideLaneService is KoboldService;

  String? get workerUnreadyMessage {
    if (!workerConfigured || workerRefusedDualLocal) return null;
    final svc = workerService;
    if (svc == null || svc.isReady) return null;
    return workerLaneUnreadyMessage(_storageService.workerBackendType);
  }

  OpenRouterService get workerRemoteService => _worker.remote;

  String get workerEvalIdentity => workerEvalIdentityNamed();

  String workerEvalIdentityNamed({String? modelKey}) => _worker.evalIdentity(service: workerService ?? _worker.remote, modelKey: modelKey);

  @visibleForTesting
  bool get debugOmlxPollerStarted => _live.omlxStarted;

  @visibleForTesting
  set debugGpuSwap(GpuSwapOccupancy? occupancy) => _lane.override = occupancy;

  @visibleForTesting
  GpuSwapOccupancy? get debugGpuSwap => _lane.current;

  @visibleForTesting
  GpuSwapOccupancy? get debugGpuSwapExpando => _lane.swap;

  @visibleForTesting
  set debugWorkerService(LLMService? service) => _workerOverride = service;

  bool get isLocal => _activeBackend == BackendType.kobold;

  bool get modelIsLocal => evalLaneIsHomeNetwork(_activeBackend.name, _openRouterService.apiUrl);

  bool get workerModelIsLocal {
    final type = _storageService.workerBackendType;
    final url = _storageService.workerRemoteApiUrl;
    return evalLaneIsHomeNetwork(type, resolvedLaneApiUrl(type, url));
  }

  bool get hasManagedProcess => _activeBackend == BackendType.kobold;

  bool get composerConnectionReady {
    if (hasManagedProcess) {
      return _koboldService.isProcessRunning || _koboldService.isStarting;
    }
    return activeService.isReady;
  }

  LLMService? serviceForModel(String selectedModelId) {
    if (hasManagedProcess) {
      final svc = activeService;
      return svc.isReady ? svc : null;
    }
    if (selectedModelId.isNotEmpty && selectedModelId != _openRouterService.modelName) {
      final apiUrl = _activeBackend == BackendType.omlx ? kOmlxApiUrl : _storageService.backendSettings.remoteApiUrl;
      return OpenRouterService(apiUrl: apiUrl, apiKey: _storageService.backendSettings.remoteApiKeyFor(apiUrl), modelName: selectedModelId);
    }
    final active = activeService;
    return active.isReady ? active : null;
  }

  bool get hasAnyManagedProcessRunning => _koboldService.isRunning;

  Future<KoboldLaunchResult?> ensureManagedBackendIsRunning({bool forGpuSwap = false, String? modelPath, String? kcppsPath}) =>
      _launcher.ensure(forGpuSwap: forGpuSwap, modelPath: modelPath, kcppsPath: kcppsPath);

  Future<KoboldLaunchResult?> reloadChatKobold() => _reload.reloadChat();

  Future<bool> loadKoboldTrial(String name, Map<String, dynamic> config) => _reload.loadTrial(name, config);

  LaneHost? laneHost({required String type, required String url, required String model, String kcpps = ''}) =>
      _storyLanes.host(type: type, url: url, model: model, kcpps: kcpps);

  LaneHost? codingLane(String model, String preset) => _storyLanes.host(type: 'kobold', url: '', model: model, kcpps: preset, coding: true);

  KoboldService get koboldService => _koboldService;
  OpenRouterService get openRouterService => _openRouterService;
  BackendManager get backendManager => _backendManager;

  LLMProvider(this._koboldService, this._openRouterService, this._storageService, this._backendManager) {
    _parts = LlmProviderParts(lane: _lane, launcher: _launcher)..attachTo(this);
    _storageService.backendSettings.bearerOverlay = superGrok.bearerFor;
    superGrok.addListener(_syncFromStorage);
    unawaited(_storageService.initialized.then((_) => superGrok.load()));
    _syncFromStorage();
    _storageService.addListener(_syncFromStorage);
    _koboldService.addListener(_onServiceChanged);
    _parts.speedTest = KoboldSpeedTestWiring(
      kobold: _koboldService,
      storage: _storageService,
      backendManager: _backendManager,
      hosts: _hosts,
      hasManagedProcess: () => hasManagedProcess,
    ).build(loadTrial: loadKoboldTrial, reloadChat: reloadChatKobold);
  }

  @override
  void dispose() {
    _storageService.removeListener(_syncFromStorage);
    _koboldService.removeListener(_onServiceChanged);
    superGrok.removeListener(_syncFromStorage);
    final backend = _storageService.backendSettings;
    if (backend.bearerOverlay == superGrok.bearerFor) {
      backend.bearerOverlay = null;
    }
    superGrok.dispose();
    _live.stop();
    final occupancy = _lane.current;
    if (occupancy != null) unawaited(occupancy.ensureMouth());
    super.dispose();
  }

  void _onServiceChanged() {
    notifyListeners();
  }

  void _syncFromStorage() {
    final typeStr = _storageService.backendSettings.backendType;
    final newType = backendTypeFromStored(typeStr);
    final cfgChanged = _configureMouth(newType);
    _maybePingRemote(newType, configChanged: cfgChanged);
    debugPrint('[LLMProvider] Synced from storage: backend=$typeStr, URL=${_storageService.backendSettings.remoteApiUrl}');

    final identity =
        '$typeStr|${_storageService.backendSettings.remoteApiUrl}|'
        '${_storageService.backendSettings.remoteModelName}|${_storageService.backendSettings.activeKcppsPath}|'
        '${_storageService.backendSettings.lastUsedModelPath}';
    if (identity != _lastModelIdentity) {
      _lastModelIdentity = identity;
      VisionSupportResolver.instance.clear();
      _syncLiveStatusSources();
      _kickLocalThinkingResolve(newType);
    }

    var notified = false;
    if (newType != _activeBackend) {
      _activeBackend = newType;
      _syncLiveStatusSources();
      notifyListeners();
      notified = true;
    }
    if (_syncWorkerFromStorage() && !notified) notifyListeners();
  }

  String? _lastModelIdentity;

  bool _configureMouth(BackendType type) {
    final b = _storageService.backendSettings;
    final apiUrl = type == BackendType.omlx ? kOmlxApiUrl : b.remoteApiUrl;
    return _openRouterService.configure(apiUrl: apiUrl, apiKey: b.remoteApiKeyFor(apiUrl), modelName: b.remoteModelName);
  }

  bool _syncWorkerFromStorage() {
    if (!_worker.sync()) return false;
    _syncLiveStatusSources();
    _lane.rebuild();
    return true;
  }

  void _kickLocalThinkingResolve(BackendType type) =>
      kickLocalThinkingResolve(type, settings: _storageService.backendSettings, openAiUrl: _openRouterService.apiUrl);

  void _maybePingRemote(BackendType type, {required bool configChanged}) {
    if (kSkipRemoteAutoPing) return;
    if (!isRemoteBackendType(type)) return;
    if (!configChanged && type == _activeBackend) return;
    unawaited(_openRouterService.refreshReachability());
  }

  Future<void> setActiveBackend(BackendType type) async {
    if (type == _activeBackend) return;

    _activeBackend = type;
    await _storageService.backendSettings.setBackendType(type.name);

    if (type != BackendType.kobold) _configureMouth(type);

    _syncLiveStatusSources();
    _maybePingRemote(type, configChanged: true);
    _kickLocalThinkingResolve(type);
    notifyListeners();
  }

  Future<void> stopAllManagedProcesses() async {
    if (_koboldService.isRunning || _koboldService.isStarting) {
      await _koboldService.stopKobold();
    }
  }
}
