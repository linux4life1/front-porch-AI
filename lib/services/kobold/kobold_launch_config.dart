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

enum KvQuant {
  f16('f16', '0', 1.0, 'None (f16): highest quality'),
  bf16('bf16', '3', 1.0, 'bf16: same size as f16, no saving'),
  q8_0('q8_0', '1', 0.53125, '8-bit (q8_0): about 50% smaller'),
  q5_1('q5_1', null, 0.375, '5-bit (q5_1): about 60% smaller'),
  q4_0('q4_0', '2', 0.28125, '4-bit (q4_0): about 75% smaller');

  const KvQuant(this.wire, this.legacyIndex, this.sizeFactor, this.label);

  final String wire;

  final String? legacyIndex;

  final double sizeFactor;
  final String label;

  bool get needsFlashAttention => this != f16 && this != bf16;

  static KvQuant parse(Object? raw) {
    final s = raw?.toString().trim().toLowerCase() ?? '';
    for (final q in values) {
      if (q.wire == s || q.legacyIndex == s) return q;
    }
    return f16;
  }
}

enum ContextManagementMode { slidingWindowAttention, fastForwardSmartCache }

enum KoboldGpuBackend { none, cuda, vulkan }

class KoboldMeasured {
  const KoboldMeasured({required this.card, required this.backend, this.engine, this.on, this.auto = false});

  final String card;
  final String backend;
  final String? engine;
  final String? on;
  final bool auto;

  bool isHere({required String card, required String backend}) => this.card == card && this.backend == backend;

  Map<String, dynamic> toJson() => {
    'card': card,
    'backend': backend,
    'engine': ?engine,
    'on': ?on,
    if (auto) 'auto': true,
  };

  static KoboldMeasured? fromJson(Object? v) {
    if (v is! Map) return null;
    final card = v['card'];
    final backend = v['backend'];
    if (card is! String || backend is! String) return null;
    final engine = v['engine'];
    final on = v['on'];
    return KoboldMeasured(
      card: card,
      backend: backend,
      engine: engine is String ? engine : null,
      on: on is String ? on : null,
      auto: v['auto'] == true,
    );
  }
}

class KoboldLaunchConfig {
  const KoboldLaunchConfig({
    this.modelPath = '',
    this.contextSize = 16384,
    this.batchSize = 512,
    this.logicalBatchSize,
    this.threads,
    this.gpuLayers = autoLayers,
    this.autofitPaddingMb,
    this.useMmap = true,
    this.useMlock = false,
    this.kvQuant = KvQuant.f16,
    this.flashAttention = true,
    this.backend = KoboldGpuBackend.none,
    this.gpuId,
    this.moreGpuIds = const [],
    this.contextMode = ContextManagementMode.fastForwardSmartCache,
    this.smartCacheSlots = 0,
    this.jinja = true,
    this.mmprojPath = '',
    this.mmprojOnCpu = false,
    this.moeExpertsOnCpu = false,
    this.moeCpuLayers,
    this.forceFit,
    this.mmq,
    this.draftModelPath = '',
    this.draftAmount,
    this.useMtp = false,
    this.contextShift = true,
    this.cudaOptions = const [],
    this.measured,
    this.extras = const {},
  });

  static const int autoLayers = -1;

  final String modelPath;
  final int contextSize;

  final int batchSize;

  final int? logicalBatchSize;

  final int? threads;

  final int gpuLayers;

  final int? autofitPaddingMb;
  final bool useMmap;
  final bool useMlock;
  final KvQuant kvQuant;
  final bool flashAttention;
  final KoboldGpuBackend backend;

  final int? gpuId;

  final List<int> moreGpuIds;
  final ContextManagementMode contextMode;

  final int smartCacheSlots;
  final bool jinja;
  final String mmprojPath;
  final bool mmprojOnCpu;

  final bool moeExpertsOnCpu;

  final int? moeCpuLayers;

  final bool? forceFit;

  final bool? mmq;

  final String draftModelPath;

  final int? draftAmount;

  final bool useMtp;

  final bool contextShift;

  final List<String> cudaOptions;

  final KoboldMeasured? measured;
  final Map<String, dynamic> extras;

  bool get layersAreAutomatic => gpuLayers < 0;

  KoboldLaunchConfig copyWith({
    String? modelPath,
    int? contextSize,
    int? batchSize,
    int? logicalBatchSize,
    bool singleBatch = false,
    int? gpuLayers,
    bool? useMmap,
    bool? useMlock,
    KvQuant? kvQuant,
    bool? flashAttention,
    KoboldGpuBackend? backend,
    int? gpuId,
    List<int>? moreGpuIds,
    ContextManagementMode? contextMode,
    int? smartCacheSlots,
    bool? jinja,
    String? mmprojPath,
    bool? moeExpertsOnCpu,
    int? moeCpuLayers,
    int? threads,
    int? autofitPaddingMb,
    bool? forceFit,
    bool? mmq,
    String? draftModelPath,
    int? draftAmount,
    bool? useMtp,
    bool? contextShift,
    bool? mmprojOnCpu,
    KoboldMeasured? measured,
  }) => KoboldLaunchConfig(
    modelPath: modelPath ?? this.modelPath,
    contextSize: contextSize ?? this.contextSize,
    batchSize: batchSize ?? this.batchSize,
    logicalBatchSize: singleBatch ? null : logicalBatchSize ?? this.logicalBatchSize,
    threads: threads ?? this.threads,
    gpuLayers: gpuLayers ?? this.gpuLayers,
    autofitPaddingMb: autofitPaddingMb ?? this.autofitPaddingMb,
    useMmap: useMmap ?? this.useMmap,
    useMlock: useMlock ?? this.useMlock,
    kvQuant: kvQuant ?? this.kvQuant,
    flashAttention: flashAttention ?? this.flashAttention,
    backend: backend ?? this.backend,
    gpuId: gpuId ?? this.gpuId,
    moreGpuIds: moreGpuIds ?? this.moreGpuIds,
    contextMode: contextMode ?? this.contextMode,
    smartCacheSlots: smartCacheSlots ?? this.smartCacheSlots,
    jinja: jinja ?? this.jinja,
    mmprojPath: mmprojPath ?? this.mmprojPath,
    mmprojOnCpu: mmprojOnCpu ?? this.mmprojOnCpu,
    moeExpertsOnCpu: moeExpertsOnCpu ?? this.moeExpertsOnCpu,
    moeCpuLayers: moeCpuLayers ?? this.moeCpuLayers,
    forceFit: forceFit ?? this.forceFit,
    mmq: mmq ?? this.mmq,
    draftModelPath: draftModelPath ?? this.draftModelPath,
    draftAmount: draftAmount ?? this.draftAmount,
    useMtp: useMtp ?? this.useMtp,
    contextShift: contextShift ?? this.contextShift,
    cudaOptions: cudaOptions,
    measured: measured ?? this.measured,
    extras: extras,
  );
}
