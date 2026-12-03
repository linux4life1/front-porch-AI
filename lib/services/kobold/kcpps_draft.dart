// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/utils/utils.dart';

import 'kobold.dart';

class KcppsDraft {
  const KcppsDraft({
    required this.name,
    this.modelPath = '',
    this.contextSize = 16384,
    this.kvQuant = KvQuant.f16,
    this.batchSize = 512,
    this.logicalBatchSize,
    this.flashAttention = true,
    this.mmq,
    this.greedy = false,
    this.manual = false,
    this.gpuLayers = 0,
    this.moeCpuLayers = 0,
    this.slots = 0,
    this.slidingWindow = false,
    this.swaLeftAsWritten,
    this.mmprojPath = '',
    this.mmprojOnCpu = false,
    this.draftModelPath = '',
    this.draftAmount,
    this.useMtp = false,
    this.threads,
    this.backend = KoboldGpuBackend.none,
    this.gpuId,
    this.moreGpuIds = const [],
    this.cudaOptions = const [],
    this.measured,
    this.extras = const {},
  });

  final String name;
  final String modelPath;
  final int contextSize;
  final KvQuant kvQuant;

  final int batchSize;
  final int? logicalBatchSize;
  final bool flashAttention;
  final bool? mmq;

  final bool greedy;

  final bool manual;
  final int gpuLayers;
  final int moeCpuLayers;

  final int slots;

  final bool slidingWindow;

  final Map<String, dynamic>? swaLeftAsWritten;

  bool get slidingWindowLeft => swaLeftAsWritten != null;
  final String mmprojPath;
  final bool mmprojOnCpu;
  final String draftModelPath;

  final int? draftAmount;

  final bool useMtp;
  final int? threads;
  final KoboldGpuBackend backend;
  final int? gpuId;

  final List<int> moreGpuIds;
  final List<String> cudaOptions;

  final KoboldMeasured? measured;
  final Map<String, dynamic> extras;

  String get chatTemplatePath => kcppsChatTemplatePath(extras);

  factory KcppsDraft.fromConfig(
    String name,
    KoboldLaunchConfig c, {
    bool recurrent = false,
    Map<String, dynamic>? raw,
  }) {
    final swa = c.contextMode == ContextManagementMode.slidingWindowAttention;
    return KcppsDraft(
      name: name,
      modelPath: c.modelPath,
      contextSize: c.contextSize,
      kvQuant: c.kvQuant,
      batchSize: c.batchSize,
      logicalBatchSize: c.logicalBatchSize,
      flashAttention: c.flashAttention,
      mmq: c.mmq,
      greedy: koboldPaddingIsGreedy(c.autofitPaddingMb),
      manual: !c.layersAreAutomatic,
      gpuLayers: c.layersAreAutomatic ? 0 : c.gpuLayers,
      moeCpuLayers: c.moeExpertsOnCpu ? c.moeCpuLayers ?? 999 : 0,
      slots: swa
          ? 0
          : koboldSmartCacheSlots(
              asked: c.smartCacheSlots,
              recurrent: recurrent,
              fastForward: true,
              contextShift: c.contextShift,
            ),
      slidingWindow: swa,
      swaLeftAsWritten: raw != null && kcppsLeavesSwaToKobold(raw)
          ? {
              for (final k in _swaCompanions)
                if (raw.containsKey(k)) k: raw[k],
            }
          : null,
      mmprojPath: c.mmprojPath,
      mmprojOnCpu: c.mmprojOnCpu,
      draftModelPath: c.draftModelPath,
      draftAmount: c.draftAmount,
      useMtp: c.useMtp,
      threads: c.threads,
      backend: c.backend,
      gpuId: c.gpuId,
      moreGpuIds: c.moreGpuIds,
      cudaOptions: c.cudaOptions,
      measured: c.measured,
      extras: c.extras,
    );
  }

  KoboldLaunchConfig toConfig({
    bool recurrent = false,
    bool rocm = false,
    bool rocmFlashAttentionFailed = false,
    String? architecture,
    bool hasSlidingWindow = false,
  }) {
    final swa = slidingWindow && hasSlidingWindow;
    final cache = koboldSmartCacheSetting(slots: slots, recurrent: recurrent);
    return koboldGeneratedPreset(
      modelPath: modelPath,
      contextSize: contextSize,
      batchSize: batchSize,
      threads: threads ?? 0,
      greedyAllocation: greedy,
      kvQuant: kvQuant,
      backend: backend,
      gpuId: gpuId,
      contextMode: swa ? ContextManagementMode.slidingWindowAttention : ContextManagementMode.fastForwardSmartCache,
      smartCacheSlots: swa ? 0 : cache.asked,
      contextShift: swa || cache.contextShift,
      mmprojPath: mmprojPath,
      architecture: architecture,
      flashAttention: flashAttention,
      rocm: rocm,
      rocmFlashAttentionFailed: rocmFlashAttentionFailed,
      flashAttentionRiskAccepted: flashAttention,
      manualLayers: manual ? gpuLayers : null,
      moeCpuLayers: manual ? moeCpuLayers : 0,
      mmq: mmq,
      draftModelPath: draftModelPath,
      draftAmount: draftAmount,
      useMtp: useMtp,
      cudaOptions: cudaOptions,
      extras: extras,
    ).copyWith(
      mmprojOnCpu: mmprojOnCpu,
      threads: threads,
      moreGpuIds: moreGpuIds,
      logicalBatchSize: logicalBatchSize,
      measured: measured,
    );
  }

  Map<String, dynamic> toMap({
    bool recurrent = false,
    bool rocm = false,
    bool rocmFlashAttentionFailed = false,
    String? architecture,
    bool hasSlidingWindow = false,
  }) {
    final map = kcppsMap(
      toConfig(
        recurrent: recurrent,
        rocm: rocm,
        rocmFlashAttentionFailed: rocmFlashAttentionFailed,
        architecture: architecture,
        hasSlidingWindow: hasSlidingWindow,
      ),
    );
    if (threads == null) map.remove('threads');
    final left = swaLeftAsWritten;
    if (left != null) {
      for (final k in ['noswa', 'useswa', ..._swaCompanions]) {
        map.remove(k);
      }
      map.addAll(left);
    }
    return map;
  }

  KcppsDraft copyWith({
    String? name,
    String? modelPath,
    int? contextSize,
    KvQuant? kvQuant,
    int? batchSize,
    int? logicalBatchSize,
    bool singleBatch = false,
    bool? flashAttention,
    bool? mmq,
    bool? greedy,
    bool? manual,
    int? gpuLayers,
    int? moeCpuLayers,
    int? slots,
    bool? slidingWindow,
    String? mmprojPath,
    bool? mmprojOnCpu,
    String? draftModelPath,
    int? draftAmount,
    bool clearDraftAmount = false,
    bool? useMtp,
    String? chatTemplatePath,
    KoboldGpuBackend? backend,
    int? gpuId,
    KoboldMeasured? measured,
    bool unmeasured = false,
  }) => KcppsDraft(
    name: name ?? this.name,
    modelPath: modelPath ?? this.modelPath,
    contextSize: contextSize ?? this.contextSize,
    kvQuant: kvQuant ?? this.kvQuant,
    batchSize: batchSize ?? this.batchSize,
    logicalBatchSize: singleBatch ? null : logicalBatchSize ?? this.logicalBatchSize,
    flashAttention: flashAttention ?? this.flashAttention,
    mmq: mmq ?? this.mmq,
    greedy: greedy ?? this.greedy,
    manual: manual ?? this.manual,
    gpuLayers: gpuLayers ?? this.gpuLayers,
    moeCpuLayers: moeCpuLayers ?? this.moeCpuLayers,
    slots: slots ?? this.slots,
    slidingWindow: slidingWindow ?? this.slidingWindow,
    swaLeftAsWritten: slidingWindow == null ? swaLeftAsWritten : null,
    mmprojPath: mmprojPath ?? this.mmprojPath,
    mmprojOnCpu: mmprojOnCpu ?? this.mmprojOnCpu,
    draftModelPath: draftModelPath ?? this.draftModelPath,
    draftAmount: clearDraftAmount ? null : draftAmount ?? this.draftAmount,
    useMtp: useMtp ?? this.useMtp,
    threads: threads,
    backend: backend ?? this.backend,
    gpuId: gpuId ?? this.gpuId,
    moreGpuIds: moreGpuIds,
    cudaOptions: cudaOptions,
    measured: unmeasured ? null : measured ?? this.measured,
    extras: chatTemplatePath == null ? extras : kcppsWithChatTemplate(extras, chatTemplatePath),
  );

  KcppsDraft editedFrom(KcppsDraft was) {
    final m = measured;
    final changed =
        batchSize != was.batchSize ||
        logicalBatchSize != was.logicalBatchSize ||
        flashAttention != was.flashAttention ||
        mmq != was.mmq;
    return m != null && identical(m, was.measured) && changed ? copyWith(unmeasured: true) : this;
  }
}

const List<String> _swaCompanions = ['nofastforward', 'swapadding'];
