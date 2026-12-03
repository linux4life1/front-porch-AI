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

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/services/embedding_service.dart';
import 'package:front_porch_ai/services/memory/memory.dart';
import 'package:front_porch_ai/services/memory/memory_vectors.dart' as memory_vectors;
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/database/database.dart';

export 'package:front_porch_ai/services/memory/retrieved_memory.dart';

class MemoryService extends ChangeNotifier {
  static const double kRagMinScore = 0.45;

  static const int kRagMinAgeMessages = 20;

  static bool isWindowEligible({
    required String candidateSessionId,
    required String currentSessionId,
    required int positionEnd,
    required int inContextStart,
  }) {
    return candidateSessionId != currentSessionId || positionEnd < inContextStart - kRagMinAgeMessages;
  }

  final EmbeddingService _embeddingService;
  final StorageService _storageService;
  AppDatabase _db;

  String? lastRetrieveError;

  late final MemoryRetriever _retriever = MemoryRetriever(
    embeddings: _embeddingService,
    db: () => _db,
    isOperational: () => isOperational,
    reportError: (error) => lastRetrieveError = error,
  );

  late final MemoryWindowEmbedder _embedder = MemoryWindowEmbedder(
    embeddings: _embeddingService,
    storage: _storageService,
    db: () => _db,
    isOperational: () => isOperational,
    onChanged: notify,
  );

  bool get isEmbedding => _embedder.isEmbedding;
  int get pendingEmbeddings => _embedder.pendingEmbeddings;

  EmbeddingService get embeddingService => _embeddingService;

  bool? Function()? chatGate;

  bool get isOperational =>
      _storageService.memorySettings.ragEnabled && (chatGate?.call() ?? true) && _embeddingService.isAvailable;

  Future<List<String>> getAllContentForCharacters(List<String> characterIds) async {
    if (characterIds.isEmpty) return [];
    final embeddings = await _db.getEmbeddingsForCharacters(characterIds);
    embeddings.sort((a, b) => a.positionStart.compareTo(b.positionStart));
    return embeddings.map((e) => e.content).toList();
  }

  MemoryService(this._embeddingService, this._storageService, this._db);

  void updateDatabase(AppDatabase db) {
    _db = db;
  }

  void notify() => notifyListeners();

  Future<({int stored, bool hasMore, bool aborted})> embedMessageWindow({
    required String sessionId,
    required String characterId,
    required List<String> formattedMessages,
    required int totalMessageCount,
    int positionOffset = 0,
    int? maxWindows,
    bool Function()? shouldContinue,
    List<bool>? lineMask,
    List<String> skipRangesStoredUnder = const [],
  }) {
    return _embedder.embed(
      sessionId: sessionId,
      characterId: characterId,
      formattedMessages: formattedMessages,
      totalMessageCount: totalMessageCount,
      positionOffset: positionOffset,
      maxWindows: maxWindows,
      shouldContinue: shouldContinue,
      lineMask: lineMask,
      skipRangesStoredUnder: skipRangesStoredUnder,
    );
  }

  Future<List<RetrievedMemory>> retrieve({
    required String queryText,
    required List<String> sourceCharacterIds,
    required String currentSessionId,
    int inContextStart = 0,
    int limit = 5,
    double minScore = kRagMinScore,
    Map<String, double>? characterPriorities,
    Set<String> sessionScopedCharacterIds = const {},
  }) => _retriever.retrieve(
    queryText: queryText,
    sourceCharacterIds: sourceCharacterIds,
    currentSessionId: currentSessionId,
    inContextStart: inContextStart,
    limit: limit,
    minScore: minScore,
    characterPriorities: characterPriorities,
    sessionScopedCharacterIds: sessionScopedCharacterIds,
  );

  Future<List<double>?> embedText(String text) async {
    await ensureEmbeddingsReady(_embeddingService);
    if (!isOperational) return null;
    final cleaned = cleanForEmbedding(text);
    if (cleaned.isEmpty) return null;
    return _embeddingService.embed(cleaned);
  }

  static List<double>? bytesToVector(Uint8List bytes, int dimensions) =>
      memory_vectors.bytesToVector(bytes, dimensions);

  static double cosineSimilarity(List<double> a, List<double> b) => memory_vectors.cosineSimilarity(a, b);
}
