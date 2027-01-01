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

import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart';

import 'package:front_porch_ai/database/database.dart';
import 'journal_day_cooling.dart' show kJournalLivedDayMeta;
import 'journal_physics.dart';
import 'pockets.dart' show sameItem;

class JournalStore {
  final AppDatabase? Function() getDb;

  final Future<List<double>?> Function(String text)? embedText;

  JournalStore({required this.getDb, this.embedText});

  Future<List<JournalMemoryData>> cardsFor(String sessionId, String characterId) async {
    final db = getDb();
    if (db == null) return const [];
    return db.getJournalCards(sessionId, characterId);
  }

  static (int?, DateTime?) stampOf(JournalMemoryData card) {
    final raw = card.metadata;
    if (raw == null || raw.isEmpty) return (null, null);
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return (null, null);
      final day = (decoded['storyDay'] as num?)?.toInt();
      final clockRaw = decoded['storyClock'] as String?;
      final clock = clockRaw == null ? null : DateTime.tryParse(clockRaw);
      return (day, clock?.toUtc());
    } catch (_) {
      return (null, null);
    }
  }

  Future<void> addCard({
    required String sessionId,
    required String characterId,
    required String content,
    required String category,
    String? emotionLabel,
    String? emotionIntensity,
    List<int> sourcePositions = const [],
    int? storyDay,
    String? storyClock,

    String? kind,

    Map<String, dynamic>? extraMetadata,

    double? heat,

    bool pinned = false,
    required int maxCards,
  }) async {
    final db = getDb();
    if (db == null) return;
    final existing = await db.getJournalCards(sessionId, characterId);
    if (existing.length >= maxCards) {
      JournalMemoryData? coldest;
      for (final card in existing) {
        if (card.pinned || JournalPhysics.isPassLockedCard(card)) {
          continue;
        }
        if (coldest == null || card.heat < coldest.heat) coldest = card;
      }
      if (coldest != null) await db.deleteJournalCard(coldest.id);
    }
    final meta = <String, dynamic>{'storyDay': ?storyDay, 'storyClock': ?storyClock, 'kind': ?kind, ...?extraMetadata};
    await db.insertJournalCard(
      JournalMemoriesCompanion(
        sessionId: Value(sessionId),
        characterId: Value(characterId),
        content: Value(content),
        category: Value(category),
        emotionLabel: Value(emotionLabel),
        emotionIntensity: Value(emotionIntensity),
        sourceMessageIds: Value(sourcePositions.isEmpty ? null : jsonEncode(sourcePositions)),
        metadata: Value(meta.isEmpty ? null : jsonEncode(meta)),
        heat: heat != null ? Value(heat.clamp(0.0, 1.0)) : const Value.absent(),
        pinned: Value(pinned),
      ),
    );
  }

  Future<JournalMemoryData?> findCardById(String id) async {
    final db = getDb();
    if (db == null || id.isEmpty) return null;
    return db.getJournalCardById(id);
  }

  Future<void> reviseCard(JournalMemoryData card, {String? content, String? feeling, List<int>? positions, String? metadata}) async {
    final db = getDb();
    if (db == null) return;
    final contentChanged = content != null && content.isNotEmpty;
    final feelingChanged = feeling != null && feeling.isNotEmpty && feeling != card.emotionLabel;
    await db.updateJournalCard(
      card.id,
      JournalMemoriesCompanion(
        sourceMessageIds: positions == null ? const Value.absent() : Value(jsonEncode(positions)),
        metadata: metadata == null ? const Value.absent() : Value(metadata),
        content: contentChanged ? Value(content) : const Value.absent(),
        emotionLabel: feelingChanged ? Value(feeling) : const Value.absent(),
        originalEmotionLabel: feelingChanged && card.originalEmotionLabel == null ? Value(card.emotionLabel) : const Value.absent(),
        heat: const Value(JournalPhysics.kMaxHeat),
        embedding: contentChanged ? const Value(null) : const Value.absent(),
        dimensions: contentChanged ? const Value(0) : const Value.absent(),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> retireCard(String id) async {
    await getDb()?.deleteJournalCard(id);
  }

  Future<void> persistCursor(String sessionId, int cursor) async {
    final db = getDb();
    if (db == null) return;
    await db.customUpdate(
      'UPDATE sessions SET summary_last_index = ? WHERE id = ?',
      variables: [Variable(cursor), Variable(sessionId)],
      updates: {db.sessions},
    );
  }

  Future<void> persistRecap(String sessionId, String recap) async {
    final db = getDb();
    if (db == null) return;
    final stored = recap.trim().isEmpty ? null : recap.trim();
    await db.customUpdate('UPDATE sessions SET summary = ? WHERE id = ?', variables: [Variable(stored), Variable(sessionId)], updates: {db.sessions});
  }

  Future<int> invalidateCardsCitingFrom(String sessionId, int fromPosition) async {
    final db = getDb();
    if (db == null) return 0;
    var removed = 0;
    for (final card in await db.getJournalCardsForSession(sessionId)) {
      final raw = card.sourceMessageIds;
      if (raw == null || raw.isEmpty) continue;
      List<dynamic> positions;
      try {
        positions = jsonDecode(raw) as List<dynamic>;
      } catch (_) {
        continue;
      }
      final cites = positions.whereType<num>().any((p) => p.toInt() >= fromPosition);
      if (cites) {
        await db.deleteJournalCard(card.id);
        removed++;
      }
    }
    return removed;
  }

  Future<int> retireItemCardsInSession(String sessionId, String itemName) async {
    final db = getDb();
    if (db == null || itemName.isEmpty) return 0;
    var n = 0;
    for (final old in await db.getJournalCardsForSession(sessionId)) {
      if (JournalPhysics.isItemCard(old) && sameItem(JournalPhysics.itemOf(old) ?? '', itemName)) {
        await db.deleteJournalCard(old.id);
        n++;
      }
    }
    return n;
  }

  Future<void> copySessionTo(String fromSessionId, String toSessionId, {required int cursor}) async {
    final db = getDb();
    if (db == null) return;
    for (final card in await db.getJournalCardsForSession(fromSessionId)) {
      final raw = card.sourceMessageIds;
      if (raw != null && raw.isNotEmpty) {
        try {
          final positions = jsonDecode(raw) as List<dynamic>;
          if (positions.whereType<num>().any((p) => p.toInt() >= cursor)) {
            continue;
          }
        } catch (_) {
          /* no-op */
        }
      }
      await db.insertJournalCard(
        JournalMemoriesCompanion(
          sessionId: Value(toSessionId),
          characterId: Value(card.characterId),
          content: Value(card.content),
          category: Value(card.category),
          emotionLabel: Value(card.emotionLabel),
          emotionIntensity: Value(card.emotionIntensity),
          originalEmotionLabel: Value(card.originalEmotionLabel),
          sourceMessageIds: Value(card.sourceMessageIds),
          metadata: Value(card.metadata),
          heat: Value(card.heat),
          pinned: Value(card.pinned),
          accessCount: Value(card.accessCount),
          embedding: Value(card.embedding),
          dimensions: Value(card.dimensions),
          lastAccessedAt: Value(card.lastAccessedAt),
        ),
      );
    }
  }

  Future<void> updateCardMetadata(JournalMemoryData card, Map<String, dynamic> merge) async {
    final db = getDb();
    if (db == null) return;
    Map<String, dynamic> meta;
    try {
      final d = card.metadata == null ? null : jsonDecode(card.metadata!);
      meta = d is Map<String, dynamic> ? d : <String, dynamic>{};
    } catch (_) {
      meta = <String, dynamic>{};
    }
    meta.addAll(merge);
    await db.updateJournalCard(card.id, JournalMemoriesCompanion(metadata: Value(jsonEncode(meta)), updatedAt: Value(DateTime.now())));
  }

  Future<void> setPinned(String id, bool pinned) async {
    final db = getDb();
    if (db == null) return;
    await db.updateJournalCard(id, JournalMemoriesCompanion(pinned: Value(pinned), updatedAt: Value(DateTime.now())));
  }

  Future<void> coolCards(String sessionId, String characterId) async {
    final db = getDb();
    if (db == null) return;
    for (final card in await db.getJournalCards(sessionId, characterId)) {
      final cooled = JournalPhysics.cooledHeat(card);
      if (cooled == card.heat) continue; // pinned or already at 0
      await db.updateJournalCard(card.id, JournalMemoriesCompanion(heat: Value(cooled)));
    }
  }

  Future<void> rewarmCard(JournalMemoryData card, {int? storyDay}) async {
    final db = getDb();
    if (db == null) return;
    if (storyDay != null) {
      await updateCardMetadata(card, {kJournalLivedDayMeta: storyDay});
    }
    await db.updateJournalCard(
      card.id,
      JournalMemoriesCompanion(
        heat: Value(card.heat < JournalPhysics.kRewarmHeat ? JournalPhysics.kRewarmHeat : card.heat),
        accessCount: Value(card.accessCount + 1),
        lastAccessedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> embedMissing(String sessionId, String characterId) async {
    final embed = embedText;
    final db = getDb();
    if (embed == null || db == null) return;
    for (final card in await db.getJournalCards(sessionId, characterId)) {
      if (card.embedding != null) continue;
      final vector = await embed(card.content);
      if (vector == null || vector.isEmpty) return; // embedder unavailable
      final bytes = Float32List.fromList(vector.map((e) => e.toDouble()).toList());
      await db.updateJournalCard(card.id, JournalMemoriesCompanion(embedding: Value(Uint8List.view(bytes.buffer)), dimensions: Value(vector.length)));
    }
  }

  Future<void> upsertBirthdayCard({
    required String sessionId,
    required String characterId,
    required String ownerKey,
    required String iso,
    required String content,
    required double heat,
    required int maxCards,
  }) async {
    final db = getDb();
    if (db == null) return;
    final existing = await db.getJournalCards(sessionId, characterId);
    JournalMemoryData? live;
    for (final c in existing) {
      if (JournalPhysics.isBirthdayCard(c) && JournalPhysics.birthdayOwnerOf(c) == ownerKey) {
        live = c;
        break;
      }
    }
    if (iso.trim().isEmpty || content.isEmpty) {
      if (live != null) await db.deleteJournalCard(live.id);
      return;
    }
    final meta = jsonEncode({'kind': 'birthday', 'owner': ownerKey, 'iso': iso});
    final h = heat.clamp(0.0, 1.0);
    if (live != null) {
      final same = live.content == content && (live.heat - h).abs() < 0.01 && live.metadata == meta;
      if (same) return;
      final textChanged = live.content != content;
      await db.updateJournalCard(
        live.id,
        JournalMemoriesCompanion(
          content: Value(content),
          heat: Value(h),
          metadata: Value(meta),
          embedding: textChanged ? const Value(null) : const Value.absent(),
          dimensions: textChanged ? const Value(0) : const Value.absent(),
          updatedAt: Value(DateTime.now()),
        ),
      );
      return;
    }
    await addCard(
      sessionId: sessionId,
      characterId: characterId,
      content: content,
      category: ownerKey == 'user' ? 'about_user' : 'moment',
      kind: 'birthday',
      extraMetadata: {'owner': ownerKey, 'iso': iso},
      heat: h,
      maxCards: maxCards,
    );
  }
}
