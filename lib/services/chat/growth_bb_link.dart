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

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:front_porch_ai/database/database.dart' show GrowthRingData;

import 'growth_boons_bogies.dart';
import 'growth_kit_seed.dart';

abstract final class BoonLink {
  static const int kNovicePercent = 80;
  static const int kSkilledPercent = 50;
  static const int kMasterPercent = 33;

  static const int kMasterCopeSteps = 2;

  static String? linkOf(GrowthRingData bogey) {
    final raw = BoonsBogies.bbOf(bogey)[BoonsBogies.kLinkedBoonKey];
    if (raw is! String) return null;
    final link = raw.trim();
    return link.isEmpty ? null : link;
  }

  static GrowthRingData? linkedBoonOf(GrowthRingData bogey, Iterable<GrowthRingData> ownerRings) {
    final link = linkOf(bogey);
    if (link == null || !BoonsBogies.isBogey(bogey)) return null;
    final boons = [
      for (final r in ownerRings)
        if (!r.retired && BoonsBogies.isBoon(r) && r.characterId == bogey.characterId) r,
    ];
    for (final r in boons) {
      if (r.id == link) return r;
    }
    final key = GrowthKitSeed.sameTextKey(link);
    for (final r in boons) {
      if (GrowthKitSeed.sameTextKey(r.content) == key) return r;
    }
    return null;
  }

  static String? boonIdForHandle(int? handle, {required String category, required List<GrowthRingData> shown}) {
    if (handle == null || category != BoonsBogies.kCategoryBogey) return null;
    if (handle < 1 || handle > shown.length) return null;
    final ring = shown[handle - 1];
    return BoonsBogies.isBoon(ring) && !ring.retired ? ring.id : null;
  }

  static int chancePercentFor(String? tier) => switch (tier) {
    'master' => kMasterPercent,
    'skilled' => kSkilledPercent,
    'novice' => kNovicePercent,
    _ => 100,
  };

  static int chancePercentOf(GrowthRingData bogey, Iterable<GrowthRingData> ownerRings) {
    final boon = linkedBoonOf(bogey, ownerRings);
    return boon == null ? 100 : chancePercentFor(BoonsBogies.tierOf(boon));
  }

  static int copeStepsFor(GrowthRingData bogey, Iterable<GrowthRingData> ownerRings) =>
      masterLinked(bogey, ownerRings) ? kMasterCopeSteps : 1;

  static bool masterLinked(GrowthRingData bogey, Iterable<GrowthRingData> ownerRings) {
    final boon = linkedBoonOf(bogey, ownerRings);
    return boon != null && BoonsBogies.tierOf(boon) == 'master';
  }

  static bool overcomeRipe({required bool pinned, required int before, required int after, int? declinedAt}) {
    if (declinedAt != null && before <= declinedAt) return false;
    return pinned || after == 0;
  }

  static const String kOfferedAtKey = 'offeredAt';

  static int? offeredAtOf(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final m = jsonDecode(payload);
      final v = m is Map ? m[kOfferedAtKey] : null;
      return v is int ? v : null;
    } catch (e) {
      debugPrint('[Growth] unreadable overcome payload: $e');
      return null;
    }
  }
}
