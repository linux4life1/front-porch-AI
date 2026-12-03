// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Pure Location-chain resolution (docs/design/locations-within-worlds.md §3).
// No DB, no Flutter: the repository feeds worlds in, gets an ordered chain,
// a climate author, or a save verdict back. The engine walks any chain; the
// two-level depth cap is editor policy, not a law of this file.

import 'package:front_porch_ai/models/world.dart';

const kWorldParentUnknown = 'That parent place no longer exists.';

const kWorldParentCycle = 'A place cannot live inside one of its own rooms.';

String placeNameKey(String name) => name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

List<World> worldChain(World leaf, World? Function(String id) lookup) {
  final chain = <World>[leaf];
  final seen = <String>{leaf.id};
  var cursor = leaf.parentWorldId;
  while (cursor != null && cursor.isNotEmpty && seen.add(cursor)) {
    final next = lookup(cursor);
    if (next == null) break;
    chain.add(next);
    cursor = next.parentWorldId;
  }
  return chain;
}

World? climateAuthorOf(List<World> chain) {
  if (chain.isEmpty || !chain.last.climateEnabled) return null;
  for (final w in chain) {
    if (w.climateEnabled) return w;
  }
  return null;
}

bool chainAllowsClimate(List<World> chain) => climateAuthorOf(chain) != null;

World? weatherOffRootOf(List<World> chain) => chain.length > 1 && !chain.last.climateEnabled ? chain.last : null;

List<World> parentPickCandidates(World? self, List<World> all, World? Function(String id) lookup) {
  bool tooDeepOrCycled(World candidate) {
    if (self != null) {
      final chain = worldChain(candidate, lookup);
      if (chain.any((w) => w.id == self.id)) return true;
    }
    final candidateDepth = worldChain(candidate, lookup).length - 1;
    final selfHeight = self == null ? 1 : _subtreeHeight(self, all, lookup, <String>{});
    return candidateDepth + selfHeight > 2;
  }

  return [
    for (final w in all)
      if (w.id != self?.id && !tooDeepOrCycled(w)) w,
  ];
}

int _subtreeHeight(World world, List<World> all, World? Function(String id) lookup, Set<String> path) {
  if (!path.add(world.id)) return 1; // ring: stop, count this node only.
  final children = all.where((w) {
    final p = w.parentWorldId;
    return p != null && p.isNotEmpty && lookup(p)?.id == world.id;
  }).toList();
  final height = children.isEmpty
      ? 1
      : 1 + children.map((c) => _subtreeHeight(c, all, lookup, path)).reduce((a, b) => a > b ? a : b);
  path.remove(world.id);
  return height;
}

List<World> reachablePlaces(World setting, List<World> all, World? Function(String id) lookup) {
  final parent = setting.parentWorldId;
  final resolvedParent = (parent == null || parent.isEmpty) ? null : lookup(parent);
  final seen = <String>{setting.id};
  bool isUnder(World w, World p) =>
      w.id != setting.id && w.parentWorldId != null && lookup(w.parentWorldId!)?.id == p.id;
  return [
    setting,
    if (resolvedParent != null && seen.add(resolvedParent.id)) resolvedParent,
    for (final w in all)
      if (isUnder(w, setting) && seen.add(w.id)) w, // children
    if (resolvedParent != null)
      for (final w in all)
        if (isUnder(w, resolvedParent) && seen.add(w.id)) w, // siblings
  ];
}

String? parentRejection({required String worldId, required String? parentId, required Map<String, String?> parents}) {
  if (parentId == null || parentId.isEmpty) return null;
  if (!parents.containsKey(parentId)) return kWorldParentUnknown;
  if (parentId == worldId) return kWorldParentCycle;
  var cursor = parents[parentId];
  final visited = <String>{parentId};
  while (cursor != null && cursor.isNotEmpty && visited.add(cursor)) {
    if (cursor == worldId) return kWorldParentCycle;
    cursor = parents[cursor];
  }
  return null;
}

List<World> climateOwnersInside(String rootId, Iterable<World> all, World? Function(String id) lookup) => [
  for (final w in all)
    if (w.id != rootId && w.climateEnabled && w.parentWorldId != null && worldChain(w, lookup).last.id == rootId) w,
];

const kWorldDefaultPlaceOutside = 'That place is not inside this world.';

bool isPlaceInside(World place, World world, World? Function(String id) lookup) =>
    place.id != world.id && worldChain(place, lookup).skip(1).any((w) => w.id == world.id);

World startingPlaceOf(World world, World? Function(String id) lookup) {
  final id = world.defaultPlaceId;
  final place = id == null ? null : lookup(id);
  return place != null && isPlaceInside(place, world, lookup) ? place : world;
}

({List<World> roots, int alsoInside}) bulkDeletePlan(
  List<World> doomed,
  Iterable<World> all,
  World? Function(String id) lookup,
) {
  final ids = {for (final d in doomed) d.id};
  final roots = [
    for (final d in doomed)
      if (!doomed.any((o) => isPlaceInside(d, o, lookup))) d,
  ];
  final alsoInside = all.where((w) => !ids.contains(w.id) && roots.any((r) => isPlaceInside(w, r, lookup))).length;
  return (roots: roots, alsoInside: alsoInside);
}

World topWorldOf(World place, World? Function(String id) lookup) => worldChain(place, lookup).last;

List<World> linkableWorldsOf(List<World> worlds, World? Function(String id) lookup) => [
  for (final w in worlds)
    if (topWorldOf(w, lookup).id == w.id) w,
];

bool refLinksWorld(
  String ref,
  World world,
  World? Function(String idOrName) resolve,
  World? Function(String id) lookup,
) {
  final w = resolve(ref);
  return w != null && topWorldOf(w, lookup).id == world.id;
}
