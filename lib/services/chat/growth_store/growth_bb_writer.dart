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

// Boons & Bogies writes (docs/design/boons-and-bogies.md §3.2): the boon
// ladder step, the bogey fire/coping step and the one-step undo restore.
// Split from GrowthRingWriter to keep both files under the size law; the
// content applier still reaches these through GrowthReview.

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

  /// Strengthen a boon one step, bump its used-pass count and store the
  /// pre-change snapshot.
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

  /// Make a bogey worse: bump its fire/worse count and derive strength from
  /// the count.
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

  /// One coping step: the fire count drops (floor 0) and strength follows it.
  /// False when the ring cannot fade (already at zero).
  ///
  /// Reached only from a coping verdict the Growth pass cited
  /// ([GrowthBogeyStore.cope]). Silence is "not offered" and never lands
  /// here (§3 absence amendment): a flaw the story left alone holds.
  /// [steps] is the linked boon's pull (2 at Master, phase 7).
  ///
  /// A pinned flaw still wears down when the story meets it: the pin stops
  /// silence and the timeline, never a scene the character actually met.
  /// Without this, the authored flaws the pin protects (a Skilled bogey
  /// defaults to pinned) could only ever leave through the Master-linked
  /// offer, and "hold it to overcome it" did nothing for them.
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

  /// An accepted Master milestone (ruling 8): the count reaches the Master
  /// floor and strength reaches established, so the trait never fades.
  /// Written only from an accepted moment ([GrowthMilestones.decide]).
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

  /// The Master latch (§3.2): set when a Master moment is rejected, cleared
  /// when a bogey falls back below the re-arm count.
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

  /// The user's pick for a bogey's linked boon (phase 7): [boonRingId], or
  /// null to unlink. Only the link key moves; kind, seed and undo stay.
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

  /// Restore a ring from its one-step undo snapshot: strength, advance count
  /// and text together, then clear the snapshot.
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

  /// Persist one reply's gauge movement for a bogey (§6): pressure and
  /// cooldown, nothing else. Fired rings go through [fireBogey].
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

  /// A fire, in one row write: park the nudge for the next reply, restart
  /// the gauge with its fresh [cooldown], and count the fire ([advance], the
  /// bogey ladder's evidence — §3.2). Strength is a pure function of the
  /// count for a bogey, so it moves with it; nothing else is touched (no
  /// content, no undo snapshot — those stay the applier's). The delivered
  /// flag clears so regen/swipe of that reply re-inject the SAME line
  /// (ruling 19) until the next user turn clears the slot.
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

  /// A faltered beat: the flaw showed and cost something, so the tally steps
  /// up one rung and strength moves with it, as it does for any count change.
  /// The nudge and the gauge belong to the beat that staged them
  /// ([fireBogey] / [recordBogeyGauge]); a verdict never re-parks a flaw, or
  /// the same flaw would narrate the reply twice.
  Future<void> stumbleBogey(GrowthRingData ring, {required int advance}) async {
    final db = getDb();
    if (db == null) return;
    await db.updateGrowthRing(
      ring.id,
      GrowthRingsCompanion(
        advanceCount: Value(advance),
        strength: Value(BoonsBogies.bogeyStrength(advance)),
        // The same one-step snapshot a cope stores, so a falter can be undone.
        metadata: Value(BoonsBogies.metadataWithUndo(ring)),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// A rejected fade card puts a Boon back at Novice strength. The count
  /// stays: the story still used it, it just is not established.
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

  /// Merge a few `metadata.bb` keys onto the row as it is saved now.
  ///
  /// Callers often still hold the ring from before a cope or a stumble.
  /// Rebuilding the pouch from that copy wipes the undo those writes just
  /// stored. This reads the row and edits only what [edit] touches.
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

  /// The arc state of a flaw: the streak of faltered beats and whether a
  /// cope has worn it down to quiet. Both ride the `metadata.bb` pouch, so
  /// no migration. The streak is what makes Master ask for falling for the
  /// flaw repeatedly rather than the plot merely visiting it, and quiet is
  /// what lets an arc wind down while the flaw stays on record.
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

  /// The prompt builder consumed the parked nudge: a second build (regen,
  /// swipe) still sees it, so only the flag moves.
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

  /// The next user turn: the slot clears so the same flaw can be rolled
  /// again later. Delivered only — a parked-but-undelivered nudge survives.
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
