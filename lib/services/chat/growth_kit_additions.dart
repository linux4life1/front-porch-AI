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
import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/character/trait_kit.dart';
import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/services/chat/group_member_realism.dart' show GroupRealismKeys;
import 'package:front_porch_ai/services/chat/growth_kit_seed.dart';
import 'package:front_porch_ai/services/chat/growth_store.dart';
import 'package:front_porch_ai/utils/character_id.dart';

class GrowthKitAdditions {
  GrowthKitAdditions({
    required this.store,
    required this.getDb,
    required this.featureOn,
    required this.openSessionId,
    required this.openBbFor,
    required this.refreshOpen,
  });

  final GrowthStore store;
  final AppDatabase? Function() getDb;

  final bool Function() featureOn;

  final String? Function() openSessionId;
  final bool Function(String ownerId) openBbFor;
  final Future<void> Function() refreshOpen;

  Future<int> forLibraryCard(CharacterCard card, List<TraitKitEntry> before) async {
    final added = GrowthKitSeed.added(before, _kit(card));
    final db = getDb();
    final dbId = card.dbId;
    if (added.isEmpty || db == null || dbId == null || !featureOn()) return 0;
    final ownerId = card.stableGroupId;
    final targets = <_Target>[
      for (final s in await db.getSessionsForCharacter(dbId)) _Target(s, ownerId, oneToOne: true),
      for (final s in await _guestSessions(db, dbId)) _Target(s, ownerId, oneToOne: true),
    ];
    return _write(targets, added, _kit(card));
  }

  Future<int> forGroupMember(String memberId, CharacterCard card, List<TraitKitEntry> before) async {
    final added = GrowthKitSeed.added(before, _kit(card));
    final db = getDb();
    if (added.isEmpty || db == null || !featureOn()) return 0;
    final row = await (db.select(db.groupMembers)..where((m) => m.id.equals(memberId))).getSingleOrNull();
    if (row == null) return 0;
    final ownerId = groupMemberStoreId(card);
    return _write(
      [for (final s in await db.getSessionsForGroup(row.groupId)) _Target(s, ownerId, oneToOne: false)],
      added,
      _kit(card),
    );
  }

  Future<int> _write(List<_Target> targets, List<TraitKitEntry> added, List<TraitKitEntry> kit) async {
    final (written, touchedOpen) = await KitSeen.exclusive(() => _writeAll(targets, added, kit));
    if (touchedOpen) await refreshOpen();
    if (written > 0) {
      debugPrint('[Growth] kit edit: $written ring(s) into ${targets.length} chat(s)');
    }
    return written;
  }

  Future<(int, bool)> _writeAll(List<_Target> targets, List<TraitKitEntry> added, List<TraitKitEntry> kit) async {
    final open = openSessionId();
    var written = 0;
    var touchedOpen = false;
    for (final t in targets) {
      final id = t.session.id;
      if (!(id == open ? openBbFor(t.ownerId) : t.bbOn)) continue;
      final all = await store.ringsFor(id, t.ownerId);
      final rings = all.where((r) => !r.retired).toList();
      final plan = GrowthKitSeed.planAdditions(added: added, activeRings: rings);
      for (final r in plan) {
        await store.addRing(
          sessionId: id,
          characterId: t.ownerId,
          content: r.characterText,
          category: r.category,
          strength: r.strength,
          pinned: r.pinned,
          metadata: r.metadata,
          advanceCount: r.advanceCount,
        );
      }
      written += plan.length;
      touchedOpen |= id == open && plan.isNotEmpty;
      final db = getDb();
      if (db == null) continue;
      if (t.oneToOne && plan.isNotEmpty && await db.getKitSeedState(id) == GrowthKitSeed.kStateUnsettled) {
        await store.setKitSeedState(id, GrowthKitSeed.kStateSettled);
      }
      final seen = {...?(await KitSeen.read(db, id))};
      final planned = {for (final r in plan) GrowthKitSeed.sameTextKey(r.characterText)};
      final live = {for (final r in rings) GrowthKitSeed.sameTextKey(r.content)};
      final heldBack = {
        for (final e in added)
          if (!planned.contains(GrowthKitSeed.sameTextKey(e.text)) && !live.contains(GrowthKitSeed.sameTextKey(e.text)))
            GrowthKitSeed.sameTextKey(e.text),
      };
      seen[t.ownerId] = {
        ...seen[t.ownerId] ?? {for (final r in all) GrowthKitSeed.sameTextKey(r.content)},
        ...KitSeen.keysOf(kit).difference(heldBack),
      };
      await KitSeen.write(db, id, seen);
    }
    return (written, touchedOpen);
  }

  Future<List<Session>> _guestSessions(AppDatabase db, String dbId) async {
    final rows = await (db.select(
      db.sessions,
    )..where((s) => s.groupId.isNull() & s.deletedAt.isNull() & s.groupRealismState.like('%sceneGuests%'))).get();
    return [
      for (final s in rows)
        if (_guestIds(s).contains(dbId)) s,
    ];
  }

  static List<String> _guestIds(Session s) {
    try {
      final json = jsonDecode(s.groupRealismState);
      final ids = json is Map ? json['sceneGuests'] : null;
      return ids is List ? ids.whereType<String>().toList() : const [];
    } catch (e) {
      debugPrint('[Growth] kit edit: unreadable guest list on ${s.id}: $e');
      return const [];
    }
  }

  static List<TraitKitEntry> _kit(CharacterCard card) => card.frontPorchExtensions?.traitKit ?? const [];
}

class _Target {
  _Target(this.session, this.ownerId, {required this.oneToOne});

  final Session session;
  final String ownerId;
  final bool oneToOne;

  bool get bbOn {
    if (oneToOne) return session.bbEnabled;
    try {
      final json = jsonDecode(session.groupRealismState);
      final per = json is Map ? json['perChar'] : null;
      final me = per is Map ? per[ownerId] : null;
      final v = me is Map ? me[GroupRealismKeys.bbSwitch] : null;
      return v is bool ? v : true;
    } catch (e) {
      debugPrint('[Growth] kit edit: unreadable group state: $e');
      return true;
    }
  }
}
