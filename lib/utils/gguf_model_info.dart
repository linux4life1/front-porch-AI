// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'gguf_weights.dart';

class GGUFKvLayer {
  const GGUFKvLayer(this.kBytesPerCell, this.vBytesPerCell, {this.sliding = false, this.block});

  final int kBytesPerCell;
  final int vBytesPerCell;

  int get bytesPerCell => kBytesPerCell + vBytesPerCell;

  final bool sliding;

  final int? block;
}

class GGUFModelInfo {
  final int nLayers;
  final int nHeads;
  final int nKvHeads;
  final int nEmbd;
  final int kvBytesPerToken;

  final int? expertCount;
  final int? expertUsedCount;
  final int? expertFfnDim;
  final int? expertSharedFfnDim;
  final int? ffnDim;
  final int? nVocab;
  final int? slidingWindow;

  final int draftHeads;

  final int? keyLength;
  final int? swaHeadDim;
  final int? leadingDenseBlockCount;

  final GGUFWeights? weights;

  final List<GGUFKvLayer>? kvLayers;

  final int recurrentStateBytes;

  final String? architecture;

  final int? perLayerInputDim;

  final int? contextLength;

  const GGUFModelInfo({
    required this.nLayers,
    required this.nHeads,
    required this.nKvHeads,
    required this.nEmbd,
    required this.kvBytesPerToken,
    this.expertCount,
    this.expertUsedCount,
    this.expertFfnDim,
    this.expertSharedFfnDim,
    this.ffnDim,
    this.nVocab,
    this.slidingWindow,
    this.draftHeads = 0,
    this.keyLength,
    this.swaHeadDim,
    this.leadingDenseBlockCount,
    this.weights,
    this.kvLayers,
    this.recurrentStateBytes = 0,
    this.perLayerInputDim,
    this.architecture,
    this.contextLength,
  });

  bool get hasSlidingWindow => (slidingWindow ?? 0) > 0 && (kvLayers?.any((l) => l.sliding) ?? true);

  bool get isMoe => (expertCount ?? 0) > 1;

  int get headDim => nHeads > 0 ? (nEmbd / nHeads).round() : 0;

  double get gpuWeightRatioWhenOffloadingExperts {
    if (!isMoe) return 1.0;
    final e = nEmbd.toDouble();
    final h = nHeads.toDouble();
    final kh = nKvHeads.toDouble();
    final ec = expertCount!.toDouble();
    final eu = expertUsedCount!.toDouble();
    final ef = (expertFfnDim ?? 0).toDouble();
    final df = (ffnDim ?? 0).toDouble();
    final se = (expertSharedFfnDim ?? 0).toDouble();
    final v = (nVocab ?? 0).toDouble();

    final attn = 2 * e * e * (1 + kh / h);
    final denseFfn = 3 * e * df;
    final sharedExp = 3 * e * se;
    final router = e * ec;
    final expFfn = 3 * e * ef;

    final embeddingParams = 2 * v * e;

    final perLayerTotal = attn + denseFfn + sharedExp + router + ec * expFfn;
    final activePerLayer = attn + denseFfn + sharedExp + router + eu * expFfn;

    final total = nLayers * perLayerTotal + embeddingParams;
    final gpuResident = nLayers * activePerLayer + embeddingParams;

    if (total <= 0) return 1.0;
    return gpuResident / total;
  }
}
