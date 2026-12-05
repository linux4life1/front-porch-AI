// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Pure vector / text helpers shared by RAG embed and retrieve.

import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/embedding_service.dart';
import 'package:front_porch_ai/utils/utils.dart';

const int kMaxEmbedChars = 2000;

String cleanForEmbedding(String text) {
  final cleaned = stripThinkTags(text);
  if (cleaned.length <= kMaxEmbedChars) return cleaned;
  return cleaned.substring(0, kMaxEmbedChars);
}

Future<void> ensureEmbeddingsReady(EmbeddingService embeddings) async {
  if (!embeddings.isAvailable) {
    debugPrint('[RAG:Memory] Checking embedding availability...');
    await embeddings.checkAvailability();
  }
}

List<double>? bytesToVector(Uint8List bytes, int dimensions) {
  try {
    final floats = Float32List.view(bytes.buffer, bytes.offsetInBytes, dimensions);
    return floats.map((f) => f.toDouble()).toList();
  } catch (e) {
    debugPrint('[MemoryService] Failed to deserialize embedding: $e');
    return null;
  }
}

double cosineSimilarity(List<double> a, List<double> b) {
  if (a.length != b.length || a.isEmpty) return 0.0;

  double dotProduct = 0.0;
  double normA = 0.0;
  double normB = 0.0;

  for (int i = 0; i < a.length; i++) {
    dotProduct += a[i] * b[i];
    normA += a[i] * a[i];
    normB += b[i] * b[i];
  }

  final denominator = sqrt(normA) * sqrt(normB);
  if (denominator == 0.0) return 0.0;

  return dotProduct / denominator;
}
