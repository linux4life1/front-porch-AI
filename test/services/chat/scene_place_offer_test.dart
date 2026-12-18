// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Scene place offer builds the move-target list for the clock judge:
// reachable places (tight hierarchy) plus attached-but-unreachable worlds.

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/models/lorebook.dart';
import 'package:front_porch_ai/models/world.dart' as world_model;
import 'package:front_porch_ai/services/chat/scene_place_offer.dart';
import '../../golden/support/fakes.dart';

world_model.World makeWorld(String id, String name, {String? parentId}) =>
    world_model.World(
      id: id,
      name: name,
      lorebook: Lorebook(entries: const []),
      parentWorldId: parentId,
    );

void main() {
  group('buildScenePlaceOffer', () {
    test('includes reachable places (parent, children, siblings)', () {
      final worlds = [
        makeWorld('root', 'Kanto & Johto'),
        makeWorld('kanto', 'Kanto', parentId: 'root'),
        makeWorld('johto', 'Johto', parentId: 'root'),
        makeWorld('saffron', 'Saffron City', parentId: 'kanto'),
        makeWorld('seafoam', 'Seafoam Islands', parentId: 'kanto'),
        makeWorld('goldenrod', 'Goldenrod City', parentId: 'johto'),
      ];
      final repo = FakeWorldRepository(worlds);

      final offer = buildScenePlaceOffer(
        enabled: true,
        primaryId: 'saffron',
        repo: repo,
        isDeclined: (_) => false,
      );

      expect(offer, isNotNull);
      final ids = offer!.map((p) => p.id).toSet();
      // Reachable: parent (Kanto), siblings (Seafoam), but NOT Goldenrod
      expect(ids, contains('kanto'));
      expect(ids, contains('seafoam'));
      expect(ids, isNot(contains('goldenrod')));
    });

    test('includes attached-but-unreachable worlds', () {
      final worlds = [
        makeWorld('root', 'Kanto & Johto'),
        makeWorld('kanto', 'Kanto', parentId: 'root'),
        makeWorld('johto', 'Johto', parentId: 'root'),
        makeWorld('saffron', 'Saffron City', parentId: 'kanto'),
        makeWorld('seafoam', 'Seafoam Islands', parentId: 'kanto'),
        makeWorld('goldenrod', 'Goldenrod City', parentId: 'johto'),
      ];
      final repo = FakeWorldRepository(worlds);

      final offer = buildScenePlaceOffer(
        enabled: true,
        primaryId: 'saffron',
        repo: repo,
        isDeclined: (_) => false,
        attachedWorldIds: [
          'goldenrod',
          'seafoam',
        ], // Seafoam is already reachable
      );

      expect(offer, isNotNull);
      final ids = offer!.map((p) => p.id).toSet();
      // Reachable places still included
      expect(ids, contains('kanto'));
      expect(ids, contains('seafoam'));
      // Attached but unreachable world now included
      expect(ids, contains('goldenrod'));
    });

    test('deduplicates attached worlds already in reachable set', () {
      final worlds = [
        makeWorld('root', 'Kanto & Johto'),
        makeWorld('kanto', 'Kanto', parentId: 'root'),
        makeWorld('saffron', 'Saffron City', parentId: 'kanto'),
        makeWorld('seafoam', 'Seafoam Islands', parentId: 'kanto'),
      ];
      final repo = FakeWorldRepository(worlds);

      final offer = buildScenePlaceOffer(
        enabled: true,
        primaryId: 'saffron',
        repo: repo,
        isDeclined: (_) => false,
        attachedWorldIds: ['kanto', 'seafoam'], // Both already reachable
      );

      expect(offer, isNotNull);
      final ids = offer!.map((p) => p.id).toList();
      // Seafoam should appear only once (from reachable, not duplicated)
      expect(ids.where((id) => id == 'seafoam').length, 1);
    });

    test('respects declined places', () {
      final worlds = [
        makeWorld('root', 'Kanto & Johto'),
        makeWorld('kanto', 'Kanto', parentId: 'root'),
        makeWorld('johto', 'Johto', parentId: 'root'),
        makeWorld('saffron', 'Saffron City', parentId: 'kanto'),
        makeWorld('goldenrod', 'Goldenrod City', parentId: 'johto'),
      ];
      final repo = FakeWorldRepository(worlds);

      final offer = buildScenePlaceOffer(
        enabled: true,
        primaryId: 'saffron',
        repo: repo,
        isDeclined: (id) => id == 'goldenrod', // Declined by user
        attachedWorldIds: ['goldenrod'],
      );

      expect(offer, isNotNull);
      final ids = offer!.map((p) => p.id).toSet();
      expect(ids, isNot(contains('goldenrod')));
    });

    test('returns null when no places are available or all are declined', () {
      final worlds = [
        makeWorld('solo', 'Solo Place'),
        makeWorld('destination', 'Destination'),
      ];
      final repo = FakeWorldRepository(worlds);

      final offer = buildScenePlaceOffer(
        enabled: true,
        primaryId: 'solo',
        repo: repo,
        isDeclined: (_) => false,
      );

      expect(offer, isNull);
      expect(
        buildScenePlaceOffer(
          enabled: true,
          primaryId: 'solo',
          repo: repo,
          isDeclined: (id) => id == 'destination',
          attachedWorldIds: ['destination'],
        ),
        isNull,
      );
    });
  });
}
