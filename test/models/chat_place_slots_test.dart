// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Primary / Lore place slot helpers.

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/models/chat_place_slots.dart';
import 'package:front_porch_ai/models/lorebook.dart';
import 'package:front_porch_ai/models/world.dart';

void main() {
  group('partitionLinkedPlaces', () {
    test('the first climate-enabled place is primary and the rest are lore', () {
      final slots = partitionLinkedPlaces(worldIds: ['a', 'b', 'c'], isClimateEnabled: (id) => id == 'b' || id == 'c');
      expect(slots.primaryId, 'b');
      expect(slots.loreIds, ['a', 'c']);

      // All climate-off: no primary, everything is lore.
      final none = partitionLinkedPlaces(worldIds: ['x', 'y'], isClimateEnabled: (_) => false);
      expect(none.primaryId, isNull);
      expect(none.loreIds, ['x', 'y']);
    });
  });

  group('primaryWorldAllowsClimate', () {
    World place({required bool climate}) => World(
      name: 'P', lorebook: Lorebook(entries: []), climateEnabled: climate,
    );

    test('weather follows the primary place, and no primary means no weather', () {
      expect(primaryWorldAllowsClimate(null), isFalse);
      expect(primaryWorldAllowsClimate(place(climate: true)), isTrue);
      expect(primaryWorldAllowsClimate(place(climate: false)), isFalse);
    });
  });

  group('attachedWorldsAllowClimate (legacy)', () {
    World place({required bool climate, String name = 'P'}) => World(
      name: name, lorebook: Lorebook(entries: []), climateEnabled: climate,
    );

    test('no attached worlds means no weather, with no temperate fallback', () {
      expect(attachedWorldsAllowClimate(const []), isFalse);
      // A lore-only list still reports climate if any climate-on place is present.
      expect(attachedWorldsAllowClimate([place(name: 'Mars', climate: true)]), isTrue);
    });
  });
}
