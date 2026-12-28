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
import 'growth_ring_codec.dart';

class GrowthBbWriter {
  final AppDatabase? Function() getDb;
  final String Function(String characterId, String text) _resolve;

  GrowthBbWriter({
    required this.getDb,
    required String Function(String characterId, String text) resolve,
  }) : _resolve = resolve;

  Future<void> reinforceBoon(
    GrowthRingData ring, {
    required int advanceCount,
    required String metadata,
    List<int> sourcePositions = const [],
  }) async {
    final db = getDb();
    if (db == null) return;
    await db.updateGrowthRing(
      ring.id,
      GrowthRingsCompanion(
        strength: Value(GrowthPhysics.reinforced(ring.strength)),
        advanceCount: Value(advanceCount),
        metadata: Value(metadata),
        sourceMessageIds: Value(
          jsonEncode(mergedGrowthReceipts(ring, sourcePositions)),
        ),
        lastReinforcedAt: Value(DateTime.now()),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> reinforceBogey(
    GrowthRingData ring, {
    required int advanceCount,
    required String metadata,
    List<int> sourcePositions = const [],
  }) async {
    final db = getDb();
    if (db == null) return;
    await db.updateGrowthRing(
      ring.id,
      GrowthRingsCompanion(
        strength: Value(BoonsBogies.bogeyStrength(advanceCount)),
        advanceCount: Value(advanceCount),
        metadata: Value(metadata),
        sourceMessageIds: Value(
          jsonEncode(mergedGrowthReceipts(ring, sourcePositions)),
        ),
        lastReinforcedAt: Value(DateTime.now()),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<bool> fadeBogey(GrowthRingData ring, {int steps = 1}) async {
    final db = getDb();
    if (db == null) return false;
    if (ring.advanceCount == 0) return false;
    final next = BoonsBogies.fadedBogeyAdvance(ring.advanceCount, steps: steps);
    await db.updateGrowthRing(
      ring.id,
      GrowthRingsCompanion(
        advanceCount: Value(next),
        strength: Value(BoonsBogies.bogeyStrength(next)),
        metadata: Value(BoonsBogies.metadataWithUndo(ring)),
        updatedAt: Value(DateTime.now()),
      ),
    );
    return true;
  }

  Future<void> crownMaster(
    GrowthRingData ring, {
    required int advance,
    required double strength,
  }) async {
    final db = getDb();
    if (db == null) return;
    await db.updateGrowthRing(
      ring.id,
      GrowthRingsCompanion(
        advanceCount: Value(advance),
        strength: Value(strength),
        masterDeclined: const Value(false),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> setMasterDeclined(GrowthRingData ring, bool declined) async {
    final db = getDb();
    if (db == null) return;
    await db.updateGrowthRing(
      ring.id,
      GrowthRingsCompanion(
        masterDeclined: Value(declined),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> setBogeyLink(GrowthRingData ring, String? boonRingId) async {
    final db = getDb();
    if (db == null) return;
    final bb = BoonsBogies.bbOf(ring);
    if (boonRingId == null || boonRingId.isEmpty) {
      bb.remove(BoonsBogies.kLinkedBoonKey);
    } else {
      bb[BoonsBogies.kLinkedBoonKey] = boonRingId;
    }
    await db.updateGrowthRing(
      ring.id,
      GrowthRingsCompanion(
        metadata: Value(BoonsBogies.metadataWithBb(ring, bb)),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> restoreUndo(GrowthRingData ring, BbUndo undo) async {
    final db = getDb();
    if (db == null) return;
    await db.updateGrowthRing(
      ring.id,
      GrowthRingsCompanion(
        strength: Value(undo.strength),
        advanceCount: Value(undo.advance),
        content: Value(_resolve(ring.characterId, undo.text)),
        metadata: Value(BoonsBogies.metadataWithoutUndo(ring)),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> recordBogeyGauge(
    GrowthRingData ring, {
    required int pressure,
    required int cooldown,
  }) async {
    final db = getDb();
    if (db == null) return;
    await db.updateGrowthRing(
      ring.id,
      GrowthRingsCompanion(
        bogeyPressure: Value(pressure),
        bogeyCooldown: Value(cooldown),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> fireBogey(
    GrowthRingData ring, {
    required String text,
    required int cooldown,
    required int advance,
  }) async {
    final db = getDb();
    if (db == null) return;
    await db.updateGrowthRing(
      ring.id,
      GrowthRingsCompanion(
        bogeyPending: Value(text),
        bogeyDelivered: const Value(false),
        bogeyPressure: const Value(0),
        bogeyCooldown: Value(cooldown),
        advanceCount: Value(advance),
        strength: Value(BoonsBogies.bogeyStrength(advance)),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> stumbleBogey(GrowthRingData ring, {required int advance}) async {
    final db = getDb();
    if (db == null) return;
    await db.updateGrowthRing(
      ring.id,
      GrowthRingsCompanion(
        advanceCount: Value(advance),
        strength: Value(BoonsBogies.bogeyStrength(advance)),
        metadata: Value(BoonsBogies.metadataWithUndo(ring)),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> restoreBoonNovice(GrowthRingData ring) async {
    final db = getDb();
    if (db == null) return;
    await db.updateGrowthRing(
      ring.id,
      GrowthRingsCompanion(
        strength: const Value(GrowthPhysics.kNewRingStrength),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> patchBb(
    String id,
    void Function(Map<String, dynamic> bb) edit,
  ) async {
    final db = getDb();
    if (db == null) return;
    final row = await (db.select(
      db.growthRings,
    )..where((g) => g.id.equals(id))).getSingleOrNull();
    if (row == null) return;
    final bb = BoonsBogies.bbOf(row);
    edit(bb);
    await db.updateGrowthRing(
      id,
      GrowthRingsCompanion(
        metadata: Value(BoonsBogies.metadataWithBb(row, bb)),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> setMisses(String ringId, int misses) => patchBb(ringId, (bb) {
    if (misses <= 0) {
      bb.remove(BoonsBogies.kMissesKey);
    } else {
      bb[BoonsBogies.kMissesKey] = misses;
    }
  });

  Future<void> setBogeyArc(
    GrowthRingData ring, {
    required int falterRun,
    required bool quiet,
  }) => patchBb(ring.id, (bb) {
    if (falterRun <= 0) {
      bb.remove(BoonsBogies.kFalterRunKey);
    } else {
      bb[BoonsBogies.kFalterRunKey] = falterRun;
    }
    if (quiet) {
      bb[BoonsBogies.kQuietKey] = true;
    } else {
      bb.remove(BoonsBogies.kQuietKey);
    }
  });

  Future<void> markBogeyDelivered(GrowthRingData ring) async {
    final db = getDb();
    if (db == null) return;
    await db.updateGrowthRing(
      ring.id,
      GrowthRingsCompanion(
        bogeyDelivered: const Value(true),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> clearDeliveredBogey(GrowthRingData ring) async {
    final db = getDb();
    if (db == null) return;
    await db.updateGrowthRing(
      ring.id,
      GrowthRingsCompanion(
        bogeyPending: const Value(null),
        bogeyDelivered: const Value(false),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }
}
