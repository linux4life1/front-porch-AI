// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Pure guards for the Worlds library planner and the parent/reachable
// resolvers (locations slice 3). No widget tree: these pin the exact
// grouping, filter and candidate rules the UI renders, so a regression in
// the plan shows here and not in a screenshot.

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/models/lorebook.dart';
import 'package:front_porch_ai/models/world.dart';
import 'package:front_porch_ai/services/world_chain.dart';
import 'package:front_porch_ai/ui/pages/worlds/world_library_rows.dart';

World w(String name, {String? parent, bool model = false, bool climate = true}) {
  final world = World(
    id: name,
    name: name,
    lorebook: Lorebook(entries: []),
    parentWorldId: parent,
    climateEnabled: climate,
  );
  if (model) world.placeTraits['madeBy'] = 'model';
  return world;
}

World? Function(String) index(List<World> all) {
  final byId = {for (final x in all) x.id: x};
  return (id) => byId[id];
}

void main() {
  group('planWorldLibrary', () {
    final town = w('Bletchfield');
    final hall = w('Town Hall', parent: 'Bletchfield');
    final tea = w('Tea Rooms', parent: 'Bletchfield');
    final station = w('Red Dust Station');
    final ghost = w('Ghost Room', parent: 'gone');
    final shadow = w('Shadow Hall', parent: 'Bletchfield', model: true);

    final library = [town, station, hall, tea, ghost, shadow];

    test('all: roots with children become sections; childless + dangling go '
        'flat; children sorted by name', () {
      final plan = planWorldLibrary(worlds: library, filter: WorldLibraryFilter.all);
      expect(plan.sections.single.root.id, 'Bletchfield');
      expect(plan.sections.single.places.map((p) => p.id), ['Shadow Hall', 'Tea Rooms', 'Town Hall']);
      expect(plan.flat.map((f) => f.id), ['Red Dust Station', 'Ghost Room']);
    });

    test('model made: only the flagged worlds, at any depth, flat', () {
      final plan = planWorldLibrary(worlds: library, filter: WorldLibraryFilter.modelMade);
      expect(plan.sections, isEmpty);
      expect(plan.flat.map((f) => f.id), ['Shadow Hall']);
    });

    test('a library with no locations is flat — the pre-locations shape', () {
      final plan = planWorldLibrary(worlds: [station], filter: WorldLibraryFilter.all);
      expect(plan.sections, isEmpty);
      expect(plan.flat.map((f) => f.id), ['Red Dust Station']);
    });

    test('placesUnder counts direct children only, resolved parents', () {
      expect(placesUnder('Bletchfield', library), 3);
      expect(placesUnder('gone', library), 0);
    });
  });

  group('libraryDisplayOrder', () {
    test('roots first with subtrees beneath, dangling parents last', () {
      final town = w('Bletchfield');
      final hall = w('Town Hall', parent: 'Bletchfield');
      final room = w('Room', parent: 'Town Hall');
      final cafe = w('Cafe', parent: 'Bletchfield');
      final lone = w('Red Dust Station');
      final ghost = w('Ghost Room', parent: 'gone');
      final order = libraryDisplayOrder([room, lone, cafe, ghost, hall, town]).map((x) => x.id).toList();
      expect(order, ['Red Dust Station', 'Ghost Room', 'Bletchfield', 'Cafe', 'Town Hall', 'Room']);
    });
  });

  group('parentPickCandidates', () {
    test('excludes self and descendants; a childless root can adopt a depth-1', () {
      final town = w('Bletchfield');
      final hall = w('Town Hall', parent: 'Bletchfield');
      final room = w('Room', parent: 'Town Hall');
      final lone = w('Lone');
      final all = [town, hall, room, lone];
      final create = parentPickCandidates(null, all, index(all));
      expect(create.map((c) => c.id), ['Bletchfield', 'Town Hall', 'Lone']);
      final reparent = parentPickCandidates(town, all, index(all));
      expect(reparent, isEmpty);
      final shallowTown = w('Quiet Ville');
      final moveUp = parentPickCandidates(shallowTown, [...all, shallowTown], index([...all, shallowTown]));
      expect(moveUp.map((c) => c.id), containsAll(['Lone', 'Bletchfield']));
    });
  });

  group('reachablePlaces', () {
    test('self, parent, children and siblings — one move step', () {
      final town = w('Bletchfield');
      final hall = w('Town Hall', parent: 'Bletchfield');
      final tea = w('Tea Rooms', parent: 'Bletchfield');
      final room = w('Back Room', parent: 'Town Hall');
      final far = w('Red Dust Station');
      final all = [town, hall, tea, room, far];
      final reach = reachablePlaces(hall, all, index(all));
      expect(reach.map((r) => r.id).toSet(), {'Town Hall', 'Bletchfield', 'Back Room', 'Tea Rooms'});
      expect(reach.map((r) => r.id), isNot(contains('Red Dust Station')));
    });

    test('a root reaches its children but has no parent or siblings', () {
      final town = w('Bletchfield');
      final hall = w('Town Hall', parent: 'Bletchfield');
      final far = w('Red Dust Station');
      final reach = reachablePlaces(town, [town, hall, far], index([town, hall, far]));
      expect(reach.map((r) => r.id).toSet(), {'Bletchfield', 'Town Hall'});
    });
  });

  group('isModelMade', () {
    test('reads the madeBy trait, ignores other values', () {
      expect(w('A', model: true).isModelMade, isTrue);
      expect(w('B').isModelMade, isFalse);
      final forged = w('C');
      forged.placeTraits['madeBy'] = 'wizard';
      expect(forged.isModelMade, isFalse);
    });
  });

  group('direct-DB rings (review #592)', () {
    test('parentPickCandidates does not stack-overflow on a cycle', () {
      final earth = w('Earth');
      final a = w('A');
      final b = w('B');
      a.parentWorldId = 'B';
      b.parentWorldId = 'A';
      final all = [earth, a, b];
      final candidates = parentPickCandidates(a, all, index(all));
      expect(candidates, isEmpty);
      final self = w('Self');
      self.parentWorldId = 'Self';
      expect(() => parentPickCandidates(self, [self, earth], index([self, earth])), returnsNormally);
    });

    test('planWorldLibrary renders ring members flat, never drops them', () {
      final a = w('A');
      final b = w('B');
      a.parentWorldId = 'B';
      b.parentWorldId = 'A';
      final plan = planWorldLibrary(worlds: [a, b], filter: WorldLibraryFilter.all);
      expect(plan.sections, isEmpty);
      expect(plan.flat.map((f) => f.id).toSet(), {'A', 'B'});
    });

    test('reachablePlaces lists the setting once on a self-parented row', () {
      final s = w('Loop');
      s.parentWorldId = 'Loop';
      final reach = reachablePlaces(s, [s], index([s]));
      expect(reach.map((r) => r.id), ['Loop']);
      final kid = w('Kid', parent: 'Loop');
      final withKid = reachablePlaces(s, [s, kid], index([s, kid]));
      expect(withKid.where((r) => r.id == 'Kid').length, 1);
    });
  });

  group('top-level worlds and depth', () {
    test('only worlds count as worlds: places inside them do not', () {
      final town = w('Bletchfield');
      final all = [
        town,
        w('Town Hall', parent: 'Bletchfield'),
        w('Back Room', parent: 'Town Hall'),
        w('Red Dust Station'),
        w('Ghost Room', parent: 'gone'),
      ];
      expect(topLevelWorldCount(all), 3);
    });

    test('placeDepthUnder: 1 inside the world, 2 inside a building', () {
      final town = w('Bletchfield');
      final hall = w('Town Hall', parent: 'Bletchfield');
      final room = w('Back Room', parent: 'Town Hall');
      final all = [town, hall, room];
      expect(placeDepthUnder('Bletchfield', hall, index(all)), 1);
      expect(placeDepthUnder('Bletchfield', room, index(all)), 2);
    });
  });

  group('bulkDeletePlan', () {
    test('sends only doomed rows with no doomed ancestor and counts the '
        'hand-made places that go with them', () {
      final wiki = w('Wiki World', model: true);
      final keep = w('Wiki Keep', parent: 'Wiki World', model: true);
      final cellar = w('Cellar', parent: 'Wiki Keep');
      final garden = w('My Garden', parent: 'Wiki World');
      final lone = w('Lone Mint', model: true);
      final other = w('Bletchfield');
      final all = [wiki, keep, cellar, garden, lone, other];
      final plan = bulkDeletePlan([wiki, keep, lone], all, index(all));
      expect(plan.roots.map((x) => x.id), ['Wiki World', 'Lone Mint']);
      expect(plan.alsoInside, 2, reason: 'Cellar and My Garden go too');
    });
  });
}
