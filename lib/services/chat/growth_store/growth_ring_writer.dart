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

import 'package:drift/drift.dart';

import 'package:front_porch_ai/database/database.dart';
import '../growth_boons_bogies.dart';
import '../growth_physics.dart';
import 'growth_bb_writer.dart';
import 'growth_ring_codec.dart';

typedef BbCapHold = Future<void> Function(GrowthRingData victim);

class GrowthRingWriter {
  final AppDatabase? Function() getDb;

  final String Function(String characterId, String text) _resolve;

  GrowthRingWriter({
    required this.getDb,
    required this._resolve,
  });

  late final GrowthBbWriter _bb = GrowthBbWriter(
    getDb: getDb,
    resolve: _resolve,
  );

  Future<void> addRing({
    required String sessionId,
    required String characterId,
    required String content,
    required String category,
    List<int> sourcePositions = const [],
    double strength = GrowthPhysics.kNewRingStrength,
    bool pinned = false,
    bool retired = false,
    String? metadata,
    int advanceCount = 0,
    BbCapHold? onBbCap,
  }) async {
    final db = getDb();
    if (db == null) return;
    if (!retired) {
      final active = (await db.getGrowthRings(
        sessionId,
        characterId,
      )).where((r) => !r.retired).toList();
      final story = active.where((r) => !BoonsBogies.isKitSeeded(r)).toList();
      if (story.length >= GrowthPhysics.kMaxActiveRings) {
        final victim = GrowthPhysics.capVictim(story);
        if (victim != null &&
            onBbCap != null &&
            BoonsBogies.isBoonOrBogey(victim)) {
          await onBbCap(victim);
          return;
        }
        if (victim != null) await _retire(db, victim.id);
      }
    }
    final now = DateTime.now();
    await db.insertGrowthRing(
      GrowthRingsCompanion(
        sessionId: Value(sessionId),
        characterId: Value(characterId),
        content: Value(_resolve(characterId, content)),
        category: Value(category),
        strength: Value(strength),
        advanceCount: Value(advanceCount),
        pinned: Value(pinned),
        retired: Value(retired),
        sourceMessageIds: Value(
          sourcePositions.isEmpty ? null : jsonEncode(sourcePositions),
        ),
        createdAt: Value(now),
        lastReinforcedAt: Value(now),
        updatedAt: Value(now),
        metadata: Value(metadata),
      ),
    );
  }

  Future<void> reinforceBoon(
    GrowthRingData ring, {
    required int advanceCount,
    required String metadata,
    List<int> sourcePositions = const [],
  }) => _bb.reinforceBoon(
    ring,
    advanceCount: advanceCount,
    metadata: metadata,
    sourcePositions: sourcePositions,
  );

  Future<void> reinforceBogey(
    GrowthRingData ring, {
    required int advanceCount,
    required String metadata,
    List<int> sourcePositions = const [],
  }) => _bb.reinforceBogey(
    ring,
    advanceCount: advanceCount,
    metadata: metadata,
    sourcePositions: sourcePositions,
  );

  Future<void> restoreUndo(GrowthRingData ring, BbUndo undo) =>
      _bb.restoreUndo(ring, undo);

  GrowthBbWriter get bb => _bb;

  Future<void> reinforceRing(
    GrowthRingData ring, {
    String? metadata,
    List<int> sourcePositions = const [],
  }) async {
    final db = getDb();
    if (db == null) return;
    await db.updateGrowthRing(
      ring.id,
      GrowthRingsCompanion(
        metadata: metadata == null ? const Value.absent() : Value(metadata),
        strength: Value(GrowthPhysics.reinforced(ring.strength)),
        sourceMessageIds: Value(
          jsonEncode(mergedGrowthReceipts(ring, sourcePositions)),
        ),
        lastReinforcedAt: Value(DateTime.now()),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> reviseRing(
    GrowthRingData ring, {
    List<int>? positions,
    required String content,
    String? category,
    String? metadata,
  }) async {
    final db = getDb();
    if (db == null) return;
    await db.updateGrowthRing(
      ring.id,
      GrowthRingsCompanion(
        sourceMessageIds: positions == null ? const Value.absent() : Value(jsonEncode(positions)),
        content: Value(_resolve(ring.characterId, content)),
        category: category == null ? const Value.absent() : Value(category),
        metadata: metadata == null ? const Value.absent() : Value(metadata),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> retireRing(String id) async {
    final db = getDb();
    if (db == null) return;
    await _retire(db, id);
  }

  Future<void> unretireRing(GrowthRingData ring) async {
    final db = getDb();
    if (db == null) return;
    await db.updateGrowthRing(
      ring.id,
      GrowthRingsCompanion(
        retired: const Value(false),
        strength: Value(
          ring.strength < GrowthPhysics.kNewRingStrength
              ? GrowthPhysics.kNewRingStrength
              : ring.strength,
        ),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> setPinned(String id, bool pinned) async {
    final db = getDb();
    if (db == null) return;
    await db.updateGrowthRing(
      id,
      GrowthRingsCompanion(
        pinned: Value(pinned),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<List<GrowthRingData>> fadeUnreinforced(
    String sessionId,
    String characterId,
    Set<String> reinforcedIds,
  ) async {
    final db = getDb();
    if (db == null) return const [];
    final held = <GrowthRingData>[];
    for (final ring in await db.getGrowthRings(sessionId, characterId)) {
      if (ring.retired || reinforcedIds.contains(ring.id)) continue;
      if (BoonsBogies.isBogey(ring)) continue;
      if (BoonsBogies.isBoon(ring)) {
        if (ring.pinned || BoonsBogies.tierOf(ring) == 'master') continue;
        if (!BoonsBogies.storyHasUsed(ring)) {
          final seed = BoonsBogies.unusedKitStrength(ring);
          if (seed != null && ring.strength + 1e-9 < seed) {
            await db.updateGrowthRing(
              ring.id,
              GrowthRingsCompanion(
                strength: Value(seed),
                updatedAt: Value(DateTime.now()),
              ),
            );
          }
          continue;
        }
        final next = (ring.strength - GrowthPhysics.kFadePerPass).clamp(
          0.0,
          1.0,
        );
        if (next <= 0.0) {
          held.add(ring);
          continue;
        }
        await db.updateGrowthRing(
          ring.id,
          GrowthRingsCompanion(strength: Value(next)),
        );
        continue;
      }
      final faded = GrowthPhysics.fadedStrength(ring);
      if (faded == ring.strength) continue; // established or pinned
      if (faded <= 0.0) {
        await _retire(db, ring.id);
      } else {
        await db.updateGrowthRing(
          ring.id,
          GrowthRingsCompanion(strength: Value(faded)),
        );
      }
    }
    return held;
  }

  Future<bool> clearLegacyColumns(
    String sessionId,
    String characterId, {
    required bool isGroup,
  }) async {
    final db = getDb();
    if (db == null) return false;
    final session = await db.getSessionById(sessionId);
    if (session == null) return false;
    if (isGroup) {
      final persMap = parseEvolvedJsonMap(session.groupEvolvedPersonalities);
      final scenMap = parseEvolvedJsonMap(session.groupEvolvedScenarios);
      persMap.remove(characterId);
      scenMap.remove(characterId);
      await db.patchSession(
        SessionsCompanion(
          id: Value(sessionId),
          groupEvolvedPersonalities: Value(jsonEncode(persMap)),
          groupEvolvedScenarios: Value(jsonEncode(scenMap)),
        ),
      );
    } else {
      await db.patchSession(
        SessionsCompanion(
          id: Value(sessionId),
          evolvedPersonality: const Value(''),
          evolvedScenario: const Value(''),
        ),
      );
    }
    return true;
  }

  Future<void> copySessionTo(
    String fromSessionId,
    String toSessionId, {
    required int cursor,
  }) async {
    final db = getDb();
    if (db == null) return;
    for (final ring in await db.getGrowthRingsForSession(fromSessionId)) {
      final raw = ring.sourceMessageIds;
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
      await db.insertGrowthRing(
        GrowthRingsCompanion(
          sessionId: Value(toSessionId),
          characterId: Value(ring.characterId),
          content: Value(ring.content),
          category: Value(ring.category),
          strength: Value(ring.strength),
          pinned: Value(ring.pinned),
          retired: Value(ring.retired),
          sourceMessageIds: Value(ring.sourceMessageIds),
          createdAt: Value(ring.createdAt),
          lastReinforcedAt: Value(ring.lastReinforcedAt),
          advanceCount: Value(ring.advanceCount),
          bogeyPressure: Value(ring.bogeyPressure),
          bogeyCooldown: Value(ring.bogeyCooldown),
          bogeyPending: Value(ring.bogeyPending),
          bogeyDelivered: Value(ring.bogeyDelivered),
          masterDeclined: Value(ring.masterDeclined),
          metadata: Value(BoonsBogies.metadataForCopy(ring)),
        ),
      );
    }
    await db.setGrowthCursor(toSessionId, cursor);
    try {
      final parent = await db.getSessionById(fromSessionId);
      final parentGroupBlobs =
          parent != null &&
          parent.groupEvolvedPersonalities.isNotEmpty &&
          parent.groupEvolvedPersonalities != '{}';
      if (parent != null &&
          (parent.evolvedPersonality.isNotEmpty ||
              parent.evolvedScenario.isNotEmpty ||
              parentGroupBlobs)) {
        await db.patchSession(
          SessionsCompanion(
            id: Value(toSessionId),
            evolvedPersonality: Value(parent.evolvedPersonality),
            evolvedScenario: Value(parent.evolvedScenario),
            groupEvolvedPersonalities: Value(parent.groupEvolvedPersonalities),
            groupEvolvedScenarios: Value(parent.groupEvolvedScenarios),
          ),
        );
      }
    } catch (_) {
      /* no-op */
    }
  }

  Future<void> carryOwnerGrowth({
    required String fromSessionId,
    required String fromCharId,
    required String toSessionId,
    required String toCharId,
    required bool fromIsGroup,
    required bool toIsGroup,
  }) async {
    final db = getDb();
    if (db == null) return;
    for (final ring in await db.getGrowthRings(fromSessionId, fromCharId)) {
      await db.insertGrowthRing(
        GrowthRingsCompanion(
          sessionId: Value(toSessionId),
          characterId: Value(toCharId),
          content: Value(ring.content),
          category: Value(ring.category),
          strength: Value(ring.strength),
          pinned: Value(ring.pinned),
          retired: Value(ring.retired),
          sourceMessageIds: Value(ring.sourceMessageIds),
          createdAt: Value(ring.createdAt),
          lastReinforcedAt: Value(ring.lastReinforcedAt),
          advanceCount: Value(ring.advanceCount),
          bogeyPressure: Value(ring.bogeyPressure),
          bogeyCooldown: Value(ring.bogeyCooldown),
          bogeyPending: Value(ring.bogeyPending),
          bogeyDelivered: Value(ring.bogeyDelivered),
          masterDeclined: Value(ring.masterDeclined),
          metadata: Value(BoonsBogies.metadataForCopy(ring)),
        ),
      );
    }
    try {
      final source = await db.getSessionById(fromSessionId);
      if (source == null) return;
      final String pers;
      final String scen;
      if (fromIsGroup) {
        pers =
            parseEvolvedJsonMap(source.groupEvolvedPersonalities)[fromCharId] ??
            '';
        scen =
            parseEvolvedJsonMap(source.groupEvolvedScenarios)[fromCharId] ?? '';
      } else {
        pers = source.evolvedPersonality;
        scen = source.evolvedScenario;
      }
      if (pers.isEmpty && scen.isEmpty) return;
      final target = await db.getSessionById(toSessionId);
      if (target == null) return;
      if (toIsGroup) {
        final persMap = parseEvolvedJsonMap(target.groupEvolvedPersonalities);
        final scenMap = parseEvolvedJsonMap(target.groupEvolvedScenarios);
        if (pers.isNotEmpty) persMap[toCharId] = pers;
        if (scen.isNotEmpty) scenMap[toCharId] = scen;
        await db.patchSession(
          SessionsCompanion(
            id: Value(toSessionId),
            groupEvolvedPersonalities: Value(jsonEncode(persMap)),
            groupEvolvedScenarios: Value(jsonEncode(scenMap)),
          ),
        );
      } else {
        await db.patchSession(
          SessionsCompanion(
            id: Value(toSessionId),
            evolvedPersonality: Value(pers),
            evolvedScenario: Value(scen),
          ),
        );
      }
    } catch (_) {
      /* no-op */
    }
  }

  Future<void> _retire(AppDatabase db, String id) => db.updateGrowthRing(
    id,
    GrowthRingsCompanion(
      retired: const Value(true),
      updatedAt: Value(DateTime.now()),
    ),
  );
}
