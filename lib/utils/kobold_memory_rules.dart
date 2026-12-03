// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'gguf_model_info.dart';

enum KoboldMemoryBackend { cuda, rocm, vulkan, metal }

const int _mib = 1024 * 1024;

int _pad256(int n) => (n + 255) ~/ 256 * 256;

int koboldContextCells(int contextSize) => _pad256(contextSize + 128);

int koboldWindowCells({required int contextSize, required int slidingWindow, required int batchSize}) {
  final full = koboldContextCells(contextSize);
  final window = _pad256((slidingWindow + batchSize).clamp(0, full));
  return (window + 128).clamp(0, full);
}

double koboldKvCacheBytes({
  required List<GGUFKvLayer> layers,
  required int contextSize,
  required int batchSize,
  required double sizeFactor,
  required bool slidingWindowOn,
  required bool flashAttention,
  int slidingWindow = 0,
  bool Function(GGUFKvLayer layer)? include,
}) {
  final full = koboldContextCells(contextSize);
  final window = koboldWindowCells(contextSize: contextSize, slidingWindow: slidingWindow, batchSize: batchSize);
  final vMax = layers.fold(0, (m, l) => l.vBytesPerCell > m ? l.vBytesPerCell : m);
  var bytes = 0.0;
  for (final layer in layers) {
    if (include != null && !include(layer)) continue;
    final cells = slidingWindowOn && layer.sliding && slidingWindow > 0 ? window : full;
    final v = flashAttention ? layer.vBytesPerCell : vMax;
    bytes += (layer.kBytesPerCell + v) * cells * sizeFactor;
  }
  return bytes;
}

double koboldComputeBytes({
  required GGUFModelInfo info,
  required int contextSize,
  required int batchSize,
  required bool slidingWindowOn,
  required bool flashAttention,
  required KoboldMemoryBackend backend,
  bool split = false,
}) {
  final b = batchSize;
  final vocab = info.nVocab ?? 262144; // the largest in common use
  final embd = info.nEmbd;
  final logits = 4.0 * vocab * b;
  final perLayer = info.perLayerInputDim ?? 0;
  final output = logits + 8.0 * embd * b + 4.0 * perLayer * (2 * info.nLayers + 8) * b;

  final full = koboldContextCells(contextSize);
  final sliding = info.hasSlidingWindow;
  final window = slidingWindowOn && sliding
      ? koboldWindowCells(contextSize: contextSize, slidingWindow: info.slidingWindow ?? 0, batchSize: b)
      : full;
  final masks = 2.0 * (full + (sliding ? window : 0));

  final heads = info.nHeads;
  final headDim = [info.keyLength ?? 0, info.swaHeadDim ?? 0, info.headDim].reduce((a, c) => a > c ? a : c);
  final perToken = masks + 4.0 * (_feedForwardFloats(info) + heads * headDim);
  var layers = perToken * b;
  if (!flashAttention) layers += 4.0 * heads * full * b;
  final attention = backend == KoboldMemoryBackend.metal ? 18.0 * full * b : 0.0;

  final margin = flashAttention ? 1.08 : 1.15;
  final vulkan = backend == KoboldMemoryBackend.vulkan;
  double largest(List<double> parts) => parts.reduce((a, c) => a > c ? a : c);
  if (vulkan && logits >= 1024 * _mib) {
    return (logits + layers) * 1.01;
  }
  final whole = largest([output * margin, layers, attention]);
  if (!split) return whole;
  return largest([whole, (logits + layers) * (vulkan ? 1.01 : margin)]);
}

double _feedForwardFloats(GGUFModelInfo info) {
  final embd = info.nEmbd;
  final dense = 3.0 * (info.ffnDim ?? 4 * embd) + 2.0 * embd;
  if (!info.isMoe) return dense;
  final used = info.expertUsedCount ?? 8;
  final moe =
      3.0 * (info.expertFfnDim ?? 0) * used +
      2.0 * embd * used +
      2.0 * embd +
      3.0 * (info.expertCount ?? 0) +
      3.0 * (info.expertSharedFfnDim ?? 0);
  final hasDense = (info.leadingDenseBlockCount ?? 0) > 0;
  return hasDense && dense > moe ? dense : moe;
}

int koboldRuntimeOverheadMb(KoboldMemoryBackend backend, {required bool flashAttention}) => switch (backend) {
  KoboldMemoryBackend.vulkan => 80,
  KoboldMemoryBackend.rocm => 300 + (flashAttention ? 30 : 230),
  KoboldMemoryBackend.cuda => 500,
  KoboldMemoryBackend.metal => 100,
};

int toMibCeil(double bytes) => (bytes / _mib).ceil();
