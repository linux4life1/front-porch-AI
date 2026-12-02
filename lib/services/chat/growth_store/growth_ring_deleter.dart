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

// Every way a Growth Ring can stop existing. It is its own class so a ring
// delete has exactly one front door, and that door makes [caller] a required
// argument: a new path cannot be added without naming itself, and the name
// lands in the tombstone row the `growth_rings` AFTER DELETE trigger writes
// (lib/database/growth_tombstones.dart). Six rings vanished from a live
// library on 2026-11-28 and nothing could be blamed; that is the hole.

import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/database/growth_tombstones.dart';
import '../growth_boons_bogies.dart';
import '../milestone_proposal.dart';

/// The delete half of [GrowthStore]. Holds no cache — the store does.
class GrowthRingDeleter {
  const GrowthRingDeleter({required this.getDb});

  final AppDatabase? Function() getDb;

  /// Hard-delete a single ring (user action in the timeline). [caller] names
  /// the surface that asked; it is copied into the ring's tombstone row.
  Future<void> deleteRing(String id, {required String caller}) async {
    final db = getDb();
    if (db == null) return;
    await db.withGrowthDeleteCaller(caller, () => db.deleteGrowthRing(id));
    debugPrint('[Growth] tombstone: ring $id removed by $caller');
  }

  /// Timeline integrity (Journal twin, audit P1.9): content at/after
  /// [fromPosition] was rewritten, so every ring CITING that region describes
  /// discarded plot — delete them (pinned included). Rings with no receipts
  /// (manual plants) are never touched. Sweeps all owners for the session.
  ///
  /// The receipt skip is why a plot rewrite can never explain a bogey that was
  /// planted by hand or seeded from a kit: those carry no receipts at all.
  Future<int> invalidateRingsCitingFrom(
    String sessionId,
    int fromPosition, {
    required String caller,
  }) async {
    final db = getDb();
    if (db == null) return 0;
    var removed = 0;
    await db.withGrowthDeleteCaller('$caller@pos=$fromPosition', () async {
      for (final ring in await db.getGrowthRingsForSession(sessionId)) {
        final raw = ring.sourceMessageIds;
        if (raw == null || raw.isEmpty) continue;
        List<dynamic> positions;
        try {
          positions = jsonDecode(raw) as List<dynamic>;
        } catch (_) {
          continue;
        }
        final cites = positions.whereType<num>().any(
          (p) => p.toInt() >= fromPosition,
        );
        if (cites) {
          if (BoonsBogies.isBoonOrBogey(ring)) {
            // The scene is already gone, so this is not a yes/no. The
            // Moments list tells the user the trait left with it.
            await db
                .into(db.growthMoments)
                .insert(
                  GrowthMomentsCompanion.insert(
                    id: const Uuid().v4(),
                    sessionId: ring.sessionId,
                    characterId: ring.characterId,
                    ringId: Value(ring.id),
                    kind: 'scene_left',
                    status: const Value('noted'),
                    seen: const Value(false),
                    payload: Value(
                      MilestoneProposal(
                        text: ring.content,
                        category: ring.category,
                        sourcePositions: [
                          for (final p in positions)
                            if (p is num) p.toInt(),
                        ],
                      ).encode(),
                    ),
                  ),
                );
          }
          await db.deleteGrowthRing(ring.id);
          removed++;
        }
      }
    });
    return removed;
  }

  /// Delete every ring for one owner in one chat (user Reset, or hard cast
  /// removal). The original card was never touched, so this fully restores
  /// the pre-growth character.
  Future<void> deleteAllFor(
    String sessionId,
    String characterId, {
    required String caller,
  }) async {
    final db = getDb();
    if (db == null) return;
    await db.withGrowthDeleteCaller(caller, () async {
      await db.deleteGrowthRingsForCharacter(sessionId, characterId);
      // Boons & Bogies moments are per owner; a reset takes them too.
      await (db.delete(db.growthMoments)..where(
            (g) =>
                g.sessionId.equals(sessionId) &
                g.characterId.equals(characterId),
          ))
          .go();
    });
    debugPrint(
      '[Growth] tombstone: every ring of $characterId in $sessionId '
      'removed by $caller',
    );
  }
}
