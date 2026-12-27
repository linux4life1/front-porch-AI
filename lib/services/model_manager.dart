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
import 'dart:io';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as path;
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/download_manager.dart';
import 'package:front_porch_ai/services/model_identity.dart';
import 'package:front_porch_ai/services/hf_readme.dart';
import 'package:front_porch_ai/services/hf_repo_files.dart';
import 'package:front_porch_ai/services/hf_search.dart';
import 'package:front_porch_ai/services/projector_pairing.dart';
import 'package:front_porch_ai/utils/utils.dart'; // GGUFModelInfo + parser, StartupTrace
import 'package:front_porch_ai/models/models.dart';

class ModelManager extends ChangeNotifier {
  final StorageService _storageService;
  final DownloadManager _downloadManager;

  List<FileSystemEntity> _models = [];

  List<String> _allGgufPaths = [];

  String _statusMessage = '';

  List<FileSystemEntity> get models => List.unmodifiable(_models);
  String get statusMessage => _statusMessage;
  String get modelsPath => path.normalize(_storageService.modelsDir.path);

  DownloadManager get downloadManager => _downloadManager;

  List<LocalModelInfo> get localModels {
    return _models.map((e) => LocalModelInfo.fromEntity(e)).toList();
  }

  Set<String> get downloadedFilenames {
    return _allGgufPaths
        .map((p) => p.split(Platform.pathSeparator).last)
        .toSet();
  }

  Map<String, DownloadTask> get downloadingFiles {
    final map = <String, DownloadTask>{};
    for (final task in _downloadManager.queue) {
      if (task.state.isActive || task.state == DownloadTaskState.paused) {
        map[task.filename] = task;
      }
    }
    return map;
  }

  ModelManager(this._storageService, this._downloadManager) {
    _init();
    _storageService.addListener(_onStorageChanged);
    _downloadManager.addListener(_onDownloadChanged);
    _downloadManager.headersFor = _hfHeaders;
  }

  Map<String, String> _hfHeaders(Uri url) => _storageService.backendSettings.hf
      .headersFor(url, Uri.parse(hfBaseUrl).host);

  String? _lastScannedRoot;
  void _onStorageChanged() {
    final root = _storageService.rootPath;
    if (root == _lastScannedRoot) return;
    _lastScannedRoot = root;
    _init();
  }

  final Set<String> _seenCompletedDownloadIds = {};

  String _queueShape = '';

  void _onDownloadChanged() {
    final completedIds = {
      for (final task in _downloadManager.completedDownloads) task.id,
    };
    final discovered = completedIds.difference(_seenCompletedDownloadIds);
    _seenCompletedDownloadIds
      ..clear()
      ..addAll(completedIds);
    final shape = [
      for (final task in _downloadManager.queue)
        '${task.id}:${task.state.name}',
    ].join(',');
    if (shape != _queueShape) {
      _queueShape = shape;
      notifyListeners();
    }
    if (discovered.isNotEmpty) {
      unawaited(refreshModels());
      unawaited(_pairProjectors());
    }
  }

  Future<void> _pairProjectors() async {
    final presets = _storageService.presetSettings;
    final pairs = ProjectorPairing.pairs(
      _downloadManager.completedDownloads,
      existing: presets.modelMmprojMap,
    );
    for (final e in pairs.entries) {
      await presets.setModelMmproj(e.key, e.value);
    }
  }

  final Map<String, GGUFModelInfo> _ggufInfoCache = {};

  final Set<String> _ggufInfoUnparseable = {};

  Future<GGUFModelInfo?> getModelArchitectureInfo(String filePath) async {
    if (_ggufInfoCache.containsKey(filePath)) {
      return _ggufInfoCache[filePath];
    }
    if (_ggufInfoUnparseable.contains(filePath)) return null;

    try {
      final info = await GGUFParser.getModelArchitectureInfo(filePath);
      if (info != null) {
        _ggufInfoCache[filePath] = info;
      } else {
        _ggufInfoUnparseable.add(filePath);
      }
      return info;
    } catch (_) {
      _ggufInfoUnparseable.add(filePath);
      return null;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _storageService.removeListener(_onStorageChanged);
    _downloadManager.removeListener(_onDownloadChanged);
    super.dispose();
  }

  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  Future<void> _init() async {
    await refreshModels();
  }

  Future<void> refreshModels() async {
    if (_storageService.rootPath == null) return;
    final traceStart = DateTime.now();
    final modelDir = _storageService.modelsDir;

    if (await modelDir.exists()) {
      try {
        final paths = await compute(_scanGgufPathsSync, modelDir.path);
        _allGgufPaths = paths;
        _models = [
          for (final p in paths)
            if (GgufSplit.isListedModel(p)) File(p),
        ];
      } catch (e) {
        print('AG_DEBUG: Error scanning models: $e');
        _models = [];
        _allGgufPaths = [];
      }
    } else {
      _models = [];
      _allGgufPaths = [];
    }
    notifyListeners();
    StartupTrace.mark(
      'ModelManager.refreshModels — ${_models.length} models in '
      '${DateTime.now().difference(traceStart).inMilliseconds}ms',
    );
  }

  Future<void> importLocalModel(String filePath) async {
    final sourceFile = File(filePath);
    if (!await sourceFile.exists()) {
      throw Exception('Source file does not exist');
    }

    if (!filePath.toLowerCase().endsWith('.gguf')) {
      throw Exception('File must be a .gguf model');
    }

    final modelDir = _storageService.modelsDir;
    if (!await modelDir.exists()) {
      await modelDir.create(recursive: true);
    }

    final fileName = path.basename(filePath);
    final destinationPath = path.join(modelDir.path, fileName);

    _statusMessage = 'Importing $fileName...';
    notifyListeners();

    try {
      await sourceFile.copy(destinationPath);
      await deleteModelShaSidecar(destinationPath);
      _statusMessage = 'Imported $fileName';
      await refreshModels();
    } catch (e) {
      _statusMessage = 'Import failed: $e';
      notifyListeners();
      rethrow;
    }
  }

  @visibleForTesting
  static String hfBaseUrl = 'https://huggingface.co';

  Future<List<HFModel>> searchHFModels(
    String query, {
    int limit = HfSearch.shown,
  }) => searchHFModelsFiltered(query, limit: limit);

  Future<List<HFModel>> searchHFModelsFiltered(
    String query, {
    int limit = HfSearch.shown,
    HfSearchOptions options = const HfSearchOptions(),
  }) async {
    final url = HfSearch.searchUri(hfBaseUrl, query, sort: options.sort);

    try {
      final response = await http.get(url, headers: _hfHeaders(url));
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return HfSearch.rank(
          data
              .map((m) => HFModel.fromSearchResult(m as Map<String, dynamic>))
              .toList(),
          limit: limit,
          options: options,
        );
      }
      print('HF Search Error: HTTP ${response.statusCode}');
    } catch (e) {
      print('HF Search Error: $e');
    }
    return [];
  }

  Future<List<HFModelFile>> getModelFiles(String repoId) async =>
      (await listModelFiles(repoId)).files;

  Future<HfFilesResult> listModelFiles(String repoId) => HfRepoFiles.list(
    hfBaseUrl,
    repoId,
    headers: _hfHeaders(Uri.parse(hfBaseUrl)),
  );

  Future<HfReadme> fetchModelCard(String repoId) => HfReadme.fetch(
    hfBaseUrl,
    repoId,
    headers: _hfHeaders(Uri.parse(hfBaseUrl)),
  );

  Future<Map<String, HFModel>> fetchFilesForModels(List<HFModel> models) async {
    const concurrency = 6;
    final fetched = List<HFModel>.of(models);
    var next = 0;

    Future<void> worker() async {
      while (next < models.length) {
        final i = next++;
        final model = models[i];
        try {
          final listed = await listModelFiles(model.id);
          fetched[i] = model.withFiles(listed.files, problem: listed.problem);
        } catch (e) {
          print('Failed to fetch files for ${model.id}: $e');
        }
      }
    }

    await Future.wait(
      List.generate(
        concurrency.clamp(1, models.isEmpty ? 1 : models.length),
        (_) => worker(),
      ),
    );
    return {for (final m in fetched) m.id: m};
  }

  DownloadTask queueDownload(HFModelFile file) {
    return _downloadManager.addDownload(
      url: file.downloadUrl,
      filename: file.localFilename,
      repoId: file.repoId,
      expectedSha256: file.sha256,
    );
  }

  List<DownloadTask> queueQuant(HfQuant quant) => [
    for (final part in quant.parts) queueDownload(part),
  ];

  bool pauseDownload(String taskId) {
    return _downloadManager.pauseDownload(taskId);
  }

  bool resumeDownload(String taskId) {
    return _downloadManager.resumeDownload(taskId);
  }

  bool cancelDownload(String taskId) {
    return _downloadManager.cancelDownload(taskId);
  }

  bool removeDownload(String taskId) {
    return _downloadManager.removeDownload(taskId);
  }

  void pauseAllDownloads() {
    _downloadManager.pauseAll();
  }

  void resumeAllDownloads() {
    _downloadManager.resumeAll();
  }

  void clearCompletedDownloads() {
    _downloadManager.clearCompleted();
  }

  Future<void> deleteModel(String filePath) async {
    final file = File(filePath);
    final existed = await file.exists();
    if (existed) {
      await file.delete();
    }
    await deleteModelShaSidecar(filePath);
    if (existed) {
      await refreshModels();
    }
  }

  List<String> getRecommendedSearchQueries(int vramMb) {
    final queries = <String>[];

    if (vramMb < 4000) {
      queries.addAll(['TinyLlama', 'Phi-2', 'Qwen-1.5-1.8B']);
    } else if (vramMb < 8000) {
      queries.addAll(['Mistral-7B', 'Llama-2-7b-chat', 'Gemma-7b']);
    } else if (vramMb < 12000) {
      queries.addAll(['Mistral-Nemo', 'Solar-10.7B', 'Yi-9B']);
    } else if (vramMb < 16000) {
      queries.addAll(['Mixtral-8x7B', 'Llama-2-13b', 'Command R']);
    } else {
      queries.addAll(['Llama-3-70B', 'Mixtral-8x22B', 'Midnight-Miqu']);
    }

    return queries;
  }
}

/// Folders the app owns under `models/` for TTS and voice-design weights.
/// Their GGUFs are not KoboldCpp chat models, so LLM discovery skips them
/// and leaves the files where the voice engines already look.
bool isManagedTtsPackDirectory(String directoryName) {
  return directoryName.startsWith('voice-design-') ||
      directoryName.startsWith('zonos3-mini-') ||
      directoryName == 'zonos3-voices-v1' ||
      directoryName.startsWith('.voice-model-');
}

bool isInsideManagedTtsPack(String filePath, {required String modelsRoot}) {
  final relative = path.relative(filePath, from: modelsRoot);
  if (relative == '.' ||
      path.isAbsolute(relative) ||
      relative.startsWith('..')) {
    return false;
  }
  return path.split(relative).any(isManagedTtsPackDirectory);
}

List<String> _scanGgufPathsSync(String rootPath) {
  final seen = <String>{};
  final results = <String>[];
  void walk(Directory dir) {
    try {
      for (final entity in dir.listSync(followLinks: true)) {
        if (entity is Directory) {
          if (isManagedTtsPackDirectory(path.basename(entity.path))) continue;
          walk(entity);
        } else if (entity.path.toLowerCase().endsWith('.gguf')) {
          String canonical;
          try {
            canonical = File(entity.path).resolveSymbolicLinksSync();
          } catch (_) {
            canonical = entity.path;
          }
          if (seen.add(canonical)) {
            results.add(entity.path);
          }
        }
      }
    } catch (e) {
      print('AG_DEBUG: Skipping inaccessible directory: ${dir.path} ($e)');
    }
  }

  walk(Directory(rootPath));
  return results;
}
