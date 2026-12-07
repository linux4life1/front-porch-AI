// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/kcpps_references.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/utils/utils.dart';

part 'kcpps_editor_controller.fit.dart';
part 'kcpps_editor_controller.timing.dart';

enum KcppsSaveResult { saved, nameTaken, invalid, failed, notLoaded }

class KcppsEditorController extends ChangeNotifier {
  KcppsEditorController({
    required this.storage,
    required this.hardware,
    required this.kobold,
    this.stories,
    this.reloadChat,
    this.loadTrial,
    this.holdForSpeedTest,
    this.models = const [],
    this.enginePath,
    Future<int> Function()? threads,
    Future<FreeMemoryMb?> Function()? readFree,
    Future<({GGUFModelInfo? info, int bytes})> Function(String path)? readModel,
    bool? unified,
  }) : library = KcppsLibrary(storage.binDir.path),
       _threads = threads ?? suggestKoboldThreads,
       _readFree = readFree,
       _readModel = readModel ?? _readGguf,
       unifiedMemory = unified ?? Platform.isMacOS;

  final StorageService storage;
  final HardwareService hardware;
  final KoboldService kobold;
  final StoryRepository? stories;

  final Future<KoboldLaunchResult?> Function()? reloadChat;

  final Future<bool> Function(String name, Map<String, dynamic> config)? loadTrial;

  final Future<void Function()> Function()? holdForSpeedTest;

  final List<String> models;

  final String? enginePath;

  Map<String, int> modelSizes = const {};
  bool mmqTiming = false;

  String? mmqStatus;
  final KcppsLibrary library;
  final Future<int> Function() _threads;
  final Future<FreeMemoryMb?> Function()? _readFree;
  final Future<({GGUFModelInfo? info, int bytes})> Function(String path) _readModel;

  final bool unifiedMemory;

  List<KcppsPreset> presets = const [];

  String? path;
  KcppsDraft draft = const KcppsDraft(name: '');
  String _saved = '';

  Map<String, dynamic>? _raw;
  Map<String, dynamic>? _opened;

  GGUFModelInfo? info;
  int? fileBytes;
  GGUFModelInfo? draftModelInfo;
  int? draftModelBytes;

  bool modelReading = false;

  FreeMemoryMb? free;
  String? engineVersion;
  bool ready = false;

  String? problem;

  List<String> unmanaged = const [];
  bool _disposed = false;

  int loads = 0;

  int _loading = 0;
  int _modelRead = 0;
  int _draftRead = 0;

  bool get dirty => _saved != _snapshot();

  bool get hasSlidingWindow => info?.hasSlidingWindow ?? false;

  bool get slidingWindowOn => draft.slidingWindow && hasSlidingWindow;

  bool get modelUnreadable => draft.modelPath.isNotEmpty && !modelReading && (info == null || fileBytes == null);

  bool get canWrite => !modelReading;

  String? get chatPreset => storage.backendSettings.activeKcppsPath;

  bool isChatPreset(String file) {
    final active = chatPreset;
    return active != null && p.equals(p.normalize(active), p.normalize(file));
  }

  Future<void> init() async {
    final engine = enginePath;
    engineVersion = engine == null ? null : await KoboldBinaryVersion.versionFor(engine);
    free = await _freeMemory();
    presets = await library.list();
    modelSizes = {for (final m in models) m: ?await _size(m)};
    final start = presets.where((e) => isChatPreset(e.path)).firstOrNull ?? presets.firstOrNull;
    if (start == null) {
      await newFromSettings();
    } else {
      await select(start.path);
    }
    ready = true;
    _notify();
  }

  static Future<int?> _size(String path) async {
    try {
      return await File(path).length();
    } on FileSystemException {
      return null;
    }
  }

  Future<FreeMemoryMb?> _freeMemory() async {
    if (_readFree case final read?) return read();
    if (kobold.isRunning || kobold.isStarting) {
      return hardware.freeBeforeEngine ?? kobold.freeBeforeLaunch;
    }
    final reading = await hardware.readFreeMemory(gpuId: storage.backendSettings.gpuId);
    hardware.freeBeforeEngine = reading;
    return reading;
  }

  Future<void> select(String file) => _load(file);

  Future<void> openFile(String file) => _load(file, asCopy: true);

  Future<void> newFromSettings() => _load(null);

  Future<void> _load(String? file, {bool asCopy = false}) async {
    final ticket = ++_loading;
    final preset = file == null ? null : await KcppsLibrary.open(file);
    if (ticket != _loading) return;
    final read = preset?.read;
    if (read is KcppsBroken) {
      problem = read.reason;
      _notify();
      return;
    }
    final ok = read as KcppsOk?;
    final b = storage.backendSettings;
    final model = ok?.config.modelPath ?? b.lastUsedModelPath ?? '';
    final seen = await _look(model);
    final helper = await _look(ok?.config.draftModelPath ?? '');
    final name = preset?.name ?? await _unusedName(model);
    final threads = ok == null ? await _threads() : null;
    if (ticket != _loading) return;

    _modelRead++;
    _draftRead++;
    modelReading = false;
    problem = null;
    path = file != null && !asCopy ? file : null;
    unmanaged = (ok?.unmanagedKeys ?? const []).where((key) => !kcppsIsTemplateKey(key)).toList();
    info = seen?.info;
    fileBytes = seen?.bytes;
    draftModelInfo = helper?.info;
    draftModelBytes = helper?.bytes;
    if (ok == null) {
      final gpu = koboldGpuFor(hardware.hardwareInfo, gpuId: b.gpuId);
      draft = KcppsDraft(
        name: name,
        modelPath: model,
        contextSize: b.contextSize,
        kvQuant: b.kvQuant,
        batchSize: b.blasBatchSize,
        flashAttention: b.flashAttentionEnabled,
        threads: threads,
        backend: gpu.backend,
        gpuId: gpu.gpuId,
        mmprojPath: storage.presetSettings.modelMmprojMap[model] ?? '',
      );
      final pair = koboldFlashAndCache(
        runs: flashAttentionRunsIf(riskAccepted: b.gemma4VulkanFlashAttention),
        flashAttention: draft.flashAttention,
        kvQuant: draft.kvQuant,
      );
      draft = draft.copyWith(flashAttention: pair.flashAttention, kvQuant: pair.kvQuant);
      draft = draft.copyWith(slots: suggestedSlots?.slots ?? 0);
      _raw = null;
      _opened = null;
      _saved = '';
    } else {
      draft = KcppsDraft.fromConfig(name, ok.config, recurrent: recurrent, raw: ok.raw);
      _raw = Map<String, dynamic>.of(ok.raw);
      _opened = _map();
      if (!ok.config.flashAttention && config.flashAttention) {
        _opened = {..._opened!, 'noflashattention': true};
      }
      _saved = path == null ? '' : _snapshot();
    }
    loads++;
    _notify();
  }

  Future<String> _unusedName(String model) async {
    final base = model.isEmpty ? 'New preset' : koboldModelName(model);
    var name = base;
    for (var n = 2; await library.exists(name); n++) {
      name = '$base $n';
    }
    return name;
  }

  void edit(KcppsDraft Function(KcppsDraft d) change) {
    draft = change(draft).editedFrom(draft);
    _notify();
  }

  Future<void> setModel(String model) async {
    draft = draft.copyWith(modelPath: model, mmprojPath: storage.presetSettings.modelMmprojMap[model] ?? '');
    info = null;
    fileBytes = null;
    modelReading = true;
    final ticket = ++_modelRead;
    _notify();
    final seen = await _look(model);
    if (ticket != _modelRead) return;
    info = seen?.info;
    fileBytes = seen?.bytes;
    modelReading = false;
    if (draft.manual) {
      draft = draft.copyWith(manual: false, gpuLayers: 0, moeCpuLayers: 0);
    }
    _notify();
  }

  Future<void> setDraftModel(String model) async {
    draft = draft.copyWith(draftModelPath: model);
    draftModelInfo = null;
    draftModelBytes = null;
    final ticket = ++_draftRead;
    _notify();
    final seen = await _look(model);
    if (ticket != _draftRead) return;
    draftModelInfo = seen?.info;
    draftModelBytes = seen?.bytes;
    _notify();
  }

  Future<({GGUFModelInfo? info, int bytes})?> _look(String path) async {
    if (path.isEmpty) return null;
    try {
      return await _readModel(path);
    } on FileSystemException catch (e) {
      debugPrint('[Presets] cannot read $path: $e');
      return null;
    }
  }

  static Future<({GGUFModelInfo? info, int bytes})> _readGguf(String path) async =>
      (info: await GGUFParser.getModelArchitectureInfo(path), bytes: await File(path).length());

  Future<KcppsSaveResult> save({bool overwrite = false}) async {
    if (!canWrite) return KcppsSaveResult.invalid;
    final name = draft.name.trim();
    final wrong = kcppsNameProblem(name);
    if (wrong != null) {
      problem = wrong;
      _notify();
      return KcppsSaveResult.invalid;
    }
    final target = library.pathFor(name);
    final current = path;
    final renamed = current != null && !p.equals(current, target);
    if ((current == null || renamed) && await library.exists(name) && !overwrite) {
      return KcppsSaveResult.nameTaken;
    }
    try {
      if (renamed) {
        await library.rename(current, name);
        await repointKcppsPreset(storage: storage, stories: stories, from: current, to: target);
      }
      final now = _map();
      final out = _raw == null ? now : kcppsMergeEdits(_raw!, _opened!, now);
      path = await library.write(name, out);
      _raw = out;
      _opened = now;
      problem = null;
      _saved = _snapshot();
      presets = await library.list();
      if (isChatPreset(path!)) {
        await storage.backendSettings.setActiveKcppsPath(path);
      }
      _notify();
      return KcppsSaveResult.saved;
    } on FileSystemException catch (e) {
      problem = 'The preset could not be saved: ${e.message}.';
      _notify();
      return KcppsSaveResult.failed;
    }
  }

  Future<KcppsSaveResult> saveAndUse({bool overwrite = false}) async {
    final result = await save(overwrite: overwrite);
    if (result != KcppsSaveResult.saved) return result;
    final file = path!;
    await storage.backendSettings.setActiveKcppsPath(file);
    if (draft.modelPath.isNotEmpty) {
      await storage.presetSettings.setModelPreset(draft.modelPath, file);
    }
    await recordKoboldModelInUse(storage);
    _notify();
    return await _reloadChat() ? result : KcppsSaveResult.notLoaded;
  }

  Future<bool> _reloadChat() async {
    final refusal = (await reloadChat?.call())?.refusal;
    if (refusal == null) return true;
    problem = refusal;
    _notify();
    return false;
  }

  Future<bool> duplicate() async {
    final from = path;
    if (from == null) return false;
    final String copy;
    try {
      copy = await library.duplicate(from);
    } on FileSystemException catch (e) {
      problem = 'The preset could not be copied: ${e.message}.';
      _notify();
      return false;
    }
    presets = await library.list();
    await select(copy);
    return true;
  }

  Future<bool> delete() async {
    final file = path;
    if (file == null) return false;
    try {
      await library.delete(file);
    } on FileSystemException catch (e) {
      problem = 'The preset could not be deleted: ${e.message}.';
      _notify();
      return false;
    }
    await repointKcppsPreset(storage: storage, stories: stories, from: file);
    presets = await library.list();
    await _load(presets.firstOrNull?.path);
    return true;
  }

  String _snapshot() => jsonEncode({'': draft.name.trim(), ..._map()});

  Map<String, dynamic> _map([KcppsDraft? form]) => (form ?? draft).toMap(
    recurrent: recurrent,
    rocm: storage.backendSettings.useRocm ?? false,
    rocmFlashAttentionFailed: storage.backendSettings.rocmFlashAttentionFailed,
    architecture: info?.architecture,
    hasSlidingWindow: hasSlidingWindow,
  );

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
