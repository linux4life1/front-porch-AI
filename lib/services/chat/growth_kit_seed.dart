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

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/character/trait_kit.dart';
import 'package:front_porch_ai/models/character_card.dart';

import 'growth_boons_bogies.dart';

class GrowthKitSeed {
  GrowthKitSeed._(); // static namespace, never instantiated

  static const int kStateUnsettled = 0;
  static const int kStateSettled = 1;
  static const int kStateDeclined = 2;

  static bool hasKit(CharacterCard card) => card.frontPorchExtensions?.traitKit.isNotEmpty ?? false;

  static List<TraitKitEntry> kitOf(CharacterCard card) => card.frontPorchExtensions?.traitKit ?? const [];

  static KitAction decide({required int state, required bool castHasKit, required bool sessionHasRings}) {
    if (state != kStateUnsettled || !castHasKit) return KitAction.none;
    return sessionHasRings ? KitAction.offer : KitAction.autoSeed;
  }

  static List<KitSeedRing> planOwner({required List<TraitKitEntry> kit, required List<GrowthRingData> activeRings}) {
    if (kit.isEmpty || activeRings.any(BoonsBogies.isKitSeeded)) {
      return const [];
    }
    var bogeys = activeRings.where(BoonsBogies.isBogey).length;
    final plan = <KitSeedRing>[];
    for (final entry in kit) {
      final bogey = entry.isBogey;
      if (bogey && bogeys >= BoonsBogies.kMaxActiveBogies) continue;
      if (bogey) bogeys++;
      plan.add(
        KitSeedRing(
          characterText: entry.text,
          category: bogey ? BoonsBogies.kCategoryBogey : 'skill',
          strength: BoonsBogies.kitSeedStrength(entry.tier),
          advanceCount: BoonsBogies.kitSeedAdvance(entry.tier, bogey: bogey),
          pinned: entry.pinned,
          metadata: bogey
              ? BoonsBogies.bogeyMetadata(seeded: true, linkedBoon: entry.linkedTo)
              : BoonsBogies.boonMetadata(seeded: true),
        ),
      );
    }
    return plan;
  }

  static List<TraitKitEntry> added(List<TraitKitEntry> before, List<TraitKitEntry> after) {
    if (after.length <= before.length) return const [];
    final known = {for (final e in before) sameTextKey(e.text)};
    return [
      for (final e in after.skip(before.length))
        if (!known.contains(sameTextKey(e.text))) e,
    ];
  }

  static List<KitSeedRing> planAdditions({
    required List<TraitKitEntry> added,
    required List<GrowthRingData> activeRings,
  }) {
    final have = {for (final r in activeRings) sameTextKey(r.content)};
    final plan = <KitSeedRing>[];
    var bogeys = activeRings.where(BoonsBogies.isBogey).length;
    for (final entry in added) {
      if (!have.add(sameTextKey(entry.text))) continue;
      if (entry.isBogey && bogeys >= BoonsBogies.kMaxActiveBogies) continue;
      if (entry.isBogey) bogeys++;
      plan.addAll(planOwner(kit: [entry], activeRings: const []));
    }
    return plan;
  }

  static String sameTextKey(String text) =>
      text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r'[.!]+$'), '');
}

abstract final class KitSeen {
  static Future<Map<String, Set<String>>?> read(AppDatabase db, String sessionId) async {
    final row = await (db.select(db.growthState)..where((g) => g.sessionId.equals(sessionId))).getSingleOrNull();
    final raw = row?.kitSeen;
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map) return null;
      return {
        for (final e in json.entries)
          if (e.value is List) '${e.key}': {...(e.value as List).whereType<String>()},
      };
    } catch (e) {
      debugPrint('[Growth] unreadable kit_seen on $sessionId: $e');
      return null;
    }
  }

  static Future<void> write(AppDatabase db, String sessionId, Map<String, Set<String>> seen) => db
      .into(db.growthState)
      .insertOnConflictUpdate(
        GrowthStateCompanion(
          sessionId: Value(sessionId),
          kitSeen: Value(jsonEncode({for (final e in seen.entries) e.key: e.value.toList()..sort()})),
        ),
      );

  static Set<String> keysOf(Iterable<TraitKitEntry> kit) => {for (final e in kit) GrowthKitSeed.sameTextKey(e.text)};

  static Future<T> exclusive<T>(Future<T> Function() run) {
    final next = _tail.then((_) => run());
    _tail = next.then<void>((_) {}, onError: (Object e) => debugPrint('[Growth] kit write failed: $e'));
    return next;
  }

  static Future<void> _tail = Future.value();
}

enum KitAction { none, autoSeed, offer }

class KitOffer {
  const KitOffer({required this.names, required this.entryCount});

  final List<String> names;
  final int entryCount;
}

class KitSeedRing {
  const KitSeedRing({
    required this.characterText,
    required this.category,
    required this.strength,
    required this.advanceCount,
    required this.pinned,
    required this.metadata,
  });

  final String characterText;
  final String category;
  final double strength;
  final int advanceCount;
  final bool pinned;
  final String metadata;
}
