// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'gguf_model_info.dart';
import 'kobold_memory_rules.dart';

const double _mib = 1024 * 1024;

class KoboldLoad {
  const KoboldLoad({
    required this.gpuLayers,
    required this.layerCount,
    required this.moeCpuBlocks,
    required this.expertBlocks,
    required this.expertBlocksOnCard,
    required this.modelMb,
    required this.expertsMb,
    required this.cacheMb,
    required this.computeMb,
    required this.overheadMb,
    required this.ramWeightsMb,
    required this.ramCacheMb,
    this.ramExpertsMb = 0,
  });

  final int gpuLayers;
  final int layerCount;

  final int moeCpuBlocks;

  final int expertBlocks;
  final int expertBlocksOnCard;

  final int modelMb;

  final int expertsMb;
  final int cacheMb;
  final int computeMb;
  final int overheadMb;

  final int ramWeightsMb;
  final int ramCacheMb;

  final int ramExpertsMb;

  int get cardMb => modelMb + expertsMb + cacheMb + computeMb + overheadMb;
  int get ramMb => ramWeightsMb + ramCacheMb;

  bool get allOnCard => gpuLayers >= layerCount && expertBlocksOnCard >= expertBlocks;
}

KoboldLoad koboldLoad({
  required GGUFModelInfo info,
  required int fileSizeBytes,
  required int contextSize,
  required int batchSize,
  required double cacheSizeFactor,
  required bool slidingWindowOn,
  required bool flashAttention,
  required KoboldMemoryBackend backend,
  int? gpuLayers,
  int moeCpuBlocks = 0,
}) {
  final blocks = info.nLayers;
  final layerCount = blocks + 1;
  final layers = (gpuLayers ?? layerCount).clamp(0, layerCount);
  final firstOnCard = blocks - (layers - 1).clamp(0, blocks);
  final moeCpu = info.isMoe ? moeCpuBlocks.clamp(0, blocks) : 0;
  final weights = _placeWeights(
    info: info,
    fileSizeBytes: fileSizeBytes,
    firstOnCard: firstOnCard,
    outputOnCard: layers >= 1,
    moeCpu: moeCpu,
    metal: backend == KoboldMemoryBackend.metal,
  );

  final cacheLayers =
      info.kvLayers ?? [GGUFKvLayer(info.kvBytesPerToken ~/ 2, info.kvBytesPerToken - info.kvBytesPerToken ~/ 2)];
  bool onCard(GGUFKvLayer l) => l.block == null || l.block! >= firstOnCard;
  double cache(bool Function(GGUFKvLayer) include) => koboldKvCacheBytes(
    layers: cacheLayers,
    contextSize: contextSize,
    batchSize: batchSize,
    sizeFactor: cacheSizeFactor,
    slidingWindowOn: slidingWindowOn,
    flashAttention: flashAttention,
    slidingWindow: info.slidingWindow ?? 0,
    include: include,
  );

  return KoboldLoad(
    gpuLayers: layers,
    layerCount: layerCount,
    moeCpuBlocks: moeCpu,
    expertBlocks: weights.expertBlocks,
    expertBlocksOnCard: weights.expertBlocksOnCard,
    modelMb: weights.modelMb,
    expertsMb: weights.expertsMb,
    cacheMb: toMibCeil(cache(onCard) + info.recurrentStateBytes),
    computeMb: toMibCeil(
      koboldComputeBytes(
        info: info,
        contextSize: contextSize,
        batchSize: batchSize,
        slidingWindowOn: slidingWindowOn,
        flashAttention: flashAttention,
        backend: backend,
        split: firstOnCard > 0,
      ),
    ),
    overheadMb: koboldRuntimeOverheadMb(backend, flashAttention: flashAttention),
    ramWeightsMb: weights.ramMb,
    ramExpertsMb: weights.ramExpertsMb,
    ramCacheMb: toMibCeil(cache((l) => !onCard(l))),
  );
}

({int modelMb, int expertsMb, int ramMb, int ramExpertsMb, int expertBlocks, int expertBlocksOnCard}) _placeWeights({
  required GGUFModelInfo info,
  required int fileSizeBytes,
  required int firstOnCard,
  required bool outputOnCard,
  required int moeCpu,
  required bool metal,
}) {
  final blocks = info.nLayers;
  final w = info.weights;
  final exact = w != null && w.total > 0;
  var expertBlocks = 0, expertBlocksOnCard = 0;
  for (var i = 0; i < blocks; i++) {
    final hasExperts = exact ? i < w.perBlockExperts.length && w.perBlockExperts[i] > 0 : info.isMoe;
    if (!hasExperts) continue;
    expertBlocks++;
    if (i >= firstOnCard && i >= moeCpu) expertBlocksOnCard++;
  }
  final counts = (expertBlocks: expertBlocks, expertBlocksOnCard: expertBlocksOnCard);

  if (metal) {
    return (
      modelMb: fileSizeBytes ~/ _mib,
      expertsMb: 0,
      ramMb: 0,
      ramExpertsMb: 0,
      expertBlocks: counts.expertBlocks,
      expertBlocksOnCard: counts.expertBlocksOnCard,
    );
  }

  if (!exact) {
    final fileMb = fileSizeBytes ~/ _mib;
    final body = (fileMb - 50).clamp(0, fileMb).toDouble();
    final expertShare = info.isMoe ? 1 - info.gpuWeightRatioWhenOffloadingExperts : 0.0;
    final perBlock = blocks > 0 ? body / blocks : 0.0;
    final cardBlocks = blocks - firstOnCard;
    final model = perBlock * cardBlocks * (1 - expertShare);
    final experts = perBlock * expertShare * counts.expertBlocksOnCard;
    final card = (model + experts).round();
    final ramExperts = perBlock * expertShare * (counts.expertBlocks - counts.expertBlocksOnCard);
    return (
      modelMb: model.round().clamp(0, card),
      expertsMb: card - model.round().clamp(0, card),
      ramMb: (fileMb - card).clamp(0, fileMb),
      ramExpertsMb: ramExperts.round(),
      expertBlocks: counts.expertBlocks,
      expertBlocksOnCard: counts.expertBlocksOnCard,
    );
  }

  var model = 0.0, experts = 0.0, ram = w.tokenEmbedding.toDouble();
  var ramExperts = 0.0;
  for (var i = 0; i < w.perBlock.length; i++) {
    final own = i < w.perBlockExperts.length ? w.perBlockExperts[i] : 0;
    if (i < firstOnCard) {
      ram += w.perBlock[i];
      ramExperts += own;
      continue;
    }
    model += w.perBlock[i] - own;
    if (i >= moeCpu) {
      experts += own;
    } else {
      ram += own;
      ramExperts += own;
    }
  }
  if (outputOnCard) {
    model += (w.tiedOutput ? w.tokenEmbedding : w.output) + w.other;
  } else {
    ram += w.output + w.other;
  }
  final card = toMibCeil(model + experts);
  final modelMb = toMibCeil(model).clamp(0, card);
  return (
    modelMb: modelMb,
    expertsMb: card - modelMb,
    ramMb: toMibCeil(ram),
    ramExpertsMb: toMibCeil(ramExperts),
    expertBlocks: counts.expertBlocks,
    expertBlocksOnCard: counts.expertBlocksOnCard,
  );
}

KoboldLoad koboldMostThatFits({
  required GGUFModelInfo info,
  required int fileSizeBytes,
  required int contextSize,
  required int batchSize,
  required double cacheSizeFactor,
  required bool slidingWindowOn,
  required bool flashAttention,
  required KoboldMemoryBackend backend,
  required int budgetMb,
}) {
  KoboldLoad load(int layers, int moeCpu) => koboldLoad(
    info: info,
    fileSizeBytes: fileSizeBytes,
    contextSize: contextSize,
    batchSize: batchSize,
    cacheSizeFactor: cacheSizeFactor,
    slidingWindowOn: slidingWindowOn,
    flashAttention: flashAttention,
    backend: backend,
    gpuLayers: layers,
    moeCpuBlocks: moeCpu,
  );
  final blocks = info.nLayers;
  final all = blocks + 1;
  if (info.isMoe) {
    for (var m = 0; m <= blocks; m++) {
      final l = load(all, m);
      if (l.cardMb <= budgetMb) return l;
    }
  }
  final moeCpu = info.isMoe ? blocks : 0;
  for (var n = all; n > 0; n--) {
    final l = load(n, moeCpu);
    if (l.cardMb <= budgetMb) return l;
  }
  return load(0, moeCpu);
}
