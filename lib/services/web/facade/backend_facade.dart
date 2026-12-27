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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/capability/capability.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/storage/settings/remote_api_key_vault.dart';
import 'package:front_porch_ai/utils/utils.dart';
import 'package:front_porch_ai/services/xai/xai.dart';
import 'package:front_porch_ai/services/web/facade/backend/backend.dart';

class BackendFacade {
  BackendFacade(this._llm, this._storage, this._models, [this._hardware]);

  final LLMProvider _llm;
  final StorageService _storage;
  final ModelManager _models;
  final HardwareService? _hardware;

  late final LocalModelCard _localModel = LocalModelCard(_llm, _storage, _models, _hardware);

  Future<void> saveChatTemplate({required String preset, String? name, String? content}) =>
      ChatTemplateSettings(_storage).save(preset: preset, name: name, content: content);

  Future<void> acceptChatTemplate(String preset) => ChatTemplateSettings(_storage).accept(preset: preset);

  Future<Map<String, dynamic>> localModel() => _localModel.localModel();

  Future<bool> setChatPreset(String? path) => _localModel.setChatPreset(path);

  Future<bool> setLocalContext(int context) => _localModel.setLocalContext(context);

  Future<Map<String, dynamic>> speedTestAsk() => _localModel.speedTestAsk();

  Future<String?> startSpeedTest() => _localModel.startSpeedTest();

  void cancelSpeedTest() => _localModel.cancelSpeedTest();

  SuperGrokAuth get superGrok => _llm.superGrok;

  Map<String, dynamic> status() {
    final k = _llm.koboldService;
    final engine = _llm.backendManager;
    return {
      'backend': _storage.backendSettings.remoteModelName.isEmpty,
      'isLocal': _llm.isLocal,
      'running': k.isRunning,
      'starting': k.isStarting,
      'phase': k.phase.name,
      'statusMessage': k.modelLoadingStatus,
      'loadedModel': _loadedModelName(),
      'remoteModel': _storage.backendSettings.remoteModelName,
      'cpuOnlyLowPerf': _hardware?.cpuOnlyLowPerf ?? false,
      'engineInstalled': engine.backendPath != null,
      'engineDownloading': engine.isDownloading,
      'engineProgress': engine.downloadProgress,
      'engineStatusMessage': engine.isDownloading ? engine.statusMessage : '',
      'engineError': engine.error ?? '',
      'localUnsupported': engine.isIntelMac,
      'isReady': _llm.activeService.isReady,
      'remoteConfigured': _llm.openRouterService.isConfigured,
      'remoteReachable': _llm.openRouterService.isReachable,
      'remoteReachability': _llm.openRouterService.reachability.name,
    };
  }

  String _loadedModelName() {
    final path = _storage.backendSettings.lastUsedModelPath;
    if (path == null || path.isEmpty) return 'No model selected';
    return path.split(RegExp(r'[/\\]')).last;
  }

  Future<String?> restart() async {
    if (_llm.hasManagedProcess) {
      final problem = await koboldLaunchProblem(_storage);
      if (problem != null) return problem;
    }
    await _llm.stopAllManagedProcesses();
    return (await _llm.ensureManagedBackendIsRunning())?.refusal;
  }

  Future<void> stop() => _llm.stopAllManagedProcesses();

  Future<List<Map<String, dynamic>>> localModels() async {
    await _models.refreshModels();
    final current = _storage.backendSettings.lastUsedModelPath;
    return _models.localModels
        .map(
          (m) => {
            'name': m.filename,
            'path': m.path,
            'sizeBytes': m.sizeBytes,
            'quant': m.quantType.name,
            'paramCountB': m.paramCountB,
            'loaded': m.path == current,
          },
        )
        .toList();
  }

  Future<bool> switchModel(String path, {void Function(String words)? onRefused}) async {
    final known = _models.localModels.any((m) => m.path == path);
    if (!known) return false;
    await selectKoboldModel(_storage, path);
    final refusal = _llm.koboldService.isProcessRunning ? (await _llm.reloadChatKobold())?.refusal : await restart();
    if (refusal != null) onRefused?.call(refusal);
    return true;
  }

  Future<bool> deleteModel(String path) async {
    final known = _models.localModels.any((m) => m.path == path);
    if (!known) return false;
    await _models.deleteModel(path);
    return true;
  }

  Map<String, dynamic> modelsFolder() => {'path': _models.modelsPath, 'custom': _storage.customModelsPath != null};

  Future<List<Map<String, dynamic>>> searchHf(String query, [Map<String, String> filters = const {}]) async {
    final results = await _models.searchHFModelsFiltered(query, options: HfSearchOptions.fromQuery(filters));
    return results
        .map(
          (m) => {
            'id': m.id,
            'name': m.name,
            'author': m.author,
            'likes': m.likes,
            'downloads': m.downloads,
            'description': m.description,
            'roleplay': m.isRoleplay,
          },
        )
        .toList();
  }

  Future<Map<String, dynamic>> modelCard(String repoId) async => (await _models.fetchModelCard(repoId)).toJson();

  Future<Map<String, dynamic>> modelFiles(String repoId) async =>
      HfFilesView.toJson(await _models.listModelFiles(repoId), vramMb: _hardware?.hardwareInfo?.vramMb ?? 0, contextSize: _storage.backendSettings.contextSize);

  Future<String?> queueDownload(String repoId, String filename) async {
    final quants = HfQuant.group(await _models.getModelFiles(repoId));
    for (final q in quants) {
      if (q.parts.any((f) => f.filename == filename)) {
        unawaited(_llm.backendManager.ensureEngineInstalled());
        return _models.queueQuant(q).first.id;
      }
    }
    return null;
  }

  Future<Map<String, dynamic>> installEngine() async {
    unawaited(_llm.backendManager.ensureEngineInstalled());
    return status();
  }

  Future<Map<String, dynamic>> recheckEngine() async {
    await _llm.backendManager.checkBackendAvailability();
    return status();
  }

  bool cancelDownload(String taskId) => _models.cancelDownload(taskId);

  ({String url, String key})? _remoteCreds(String? apiUrl, String? apiKey) {
    final b = _storage.backendSettings;
    final override = apiUrl != null && apiUrl.trim().isNotEmpty;
    final activeUrl = _llm.activeBackend == BackendType.omlx ? kOmlxApiV1 : b.remoteApiUrl;
    final url = override ? apiUrl.trim() : activeUrl;
    final key = (apiKey != null && apiKey.isNotEmpty) ? apiKey : b.remoteApiKeyFor(url);
    if (override) {
      final uri = Uri.tryParse(url);
      if (uri == null || !isSafeOutboundUrl(uri)) return null;
    }
    return (url: url, key: key);
  }

  Future<List<Map<String, dynamic>>> remoteModels({String? apiUrl, String? apiKey}) async {
    final c = _remoteCreds(apiUrl, apiKey);
    if (c == null) return [];
    final svc = OpenRouterService(apiUrl: c.url, apiKey: c.key);
    final models = await svc.fetchAvailableModels();
    if (models.isNotEmpty && !remoteApiUrlIsTrustedRouter(c.url)) {
      _llm.openRouterService.noteReachable(apiUrl: c.url, apiKey: c.key);
    }
    return models.map((m) => {'id': m.id, 'name': m.name, 'pricing': m.pricingLabel, 'free': m.isFree}).toList();
  }

  Future<Map<String, dynamic>> reasoningMenu({required String model, String? apiUrl, String? apiKey}) async {
    if (_llm.activeBackend == BackendType.omlx) {
      await ReasoningSupportResolver.instance.resolveOmlx(
        apiUrl: kOmlxApiV1,
        modelName: model,
        apiKey: apiKey ?? _storage.backendSettings.remoteApiKeyFor(kOmlxApiV1),
      );
      return {
        'efforts': reasoningEffortChipsFor(model),
        'mandatory': reasoningEffortIsMandatory(model),
        'localSupport': ReasoningSupportResolver.instance.peek(model)?.name,
      };
    }
    final stored = _storage.backendSettings.remoteApiUrl;
    if (isLocalRemoteUrl(stored)) {
      await ReasoningSupportResolver.instance.resolveLmStudio(
        apiUrl: stored,
        modelName: model,
        apiKey: apiKey ?? _storage.backendSettings.remoteApiKeyFor(stored),
      );
      return {
        'efforts': reasoningEffortChipsFor(model),
        'mandatory': reasoningEffortIsMandatory(model),
        'localSupport': ReasoningSupportResolver.instance.peek(model)?.name,
      };
    }
    final c = _remoteCreds(apiUrl, apiKey);
    if (c == null) {
      return {'efforts': reasoningEffortChipsFor(model), 'mandatory': reasoningEffortIsMandatory(model)};
    }
    await probeReasoningEfforts(model: model, apiUrl: c.url, apiKey: c.key);
    return {'efforts': reasoningEffortChipsFor(model), 'mandatory': reasoningEffortIsMandatory(model)};
  }

  Future<String> testRemoteConnection({String? apiUrl, String? apiKey}) async {
    final c = _remoteCreds(apiUrl, apiKey);
    if (c == null) {
      return 'Connection refused: URL is not a public http(s) address.';
    }
    final svc = OpenRouterService(apiUrl: c.url, apiKey: c.key);
    final message = await svc.testConnection();
    if (svc.reachability == RemoteReachability.reachable) {
      _llm.openRouterService.noteReachable(apiUrl: c.url, apiKey: c.key);
    }
    return message;
  }

  bool pauseDownload(String taskId) => _models.downloadManager.pauseDownload(taskId);
  bool resumeDownload(String taskId) => _models.downloadManager.resumeDownload(taskId);
  void pauseAllDownloads() => _models.downloadManager.pauseAll();
  void resumeAllDownloads() => _models.downloadManager.resumeAll();
  void clearCompletedDownloads() => _models.downloadManager.clearCompleted();

  Map<String, dynamic> downloadsState() {
    final dm = _models.downloadManager;
    return {
      'downloads': dm.queue
          .map(
            (t) => {
              'id': t.id,
              'filename': t.filename,
              'repoId': t.repoId,
              'state': t.state.name,
              'progress': t.progress,
              'bytesDownloaded': t.bytesDownloaded,
              'totalBytes': t.totalBytes,
              'speedBytesPerSec': t.speedBytesPerSec,
              'etaSeconds': t.etaSeconds,
              'status': t.statusString,
              'errorMessage': t.errorMessage,
            },
          )
          .toList(),
      'overallProgress': dm.overallProgress,
      'overallSpeed': dm.overallSpeed,
      'activeCount': dm.activeDownloads.length,
    };
  }

  Map<String, dynamic>? hardware() {
    final h = _hardware?.hardwareInfo;
    if (h == null) return null;
    return {
      'gpuName': h.gpuName,
      'vramMb': h.vramMb,
      'ramMb': h.ramMb,
      'vendor': h.vendor,
      'hasCuda': h.hasCuda,
      'hasRocm': h.hasRocm,
      'hasMetal': h.hasMetal,
      'isSharedMemory': h.isSharedMemory,
      'detecting': _hardware?.isDetecting ?? false,
      'gpuLayersManual': _storage.backendSettings.gpuLayersManual,
      'gpuLayers': _storage.backendSettings.gpuLayers,
      'gpuLayersRetired': _storage.backendSettings.retiredGpuLayers,
    };
  }

  Future<Map<String, dynamic>?> redetectHardware() async {
    await _hardware?.detectHardware();
    return hardware();
  }

  List<String> recommendations() => _models.getRecommendedSearchQueries(_hardware?.hardwareInfo?.vramMb ?? 0);
}
