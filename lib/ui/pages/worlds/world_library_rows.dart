// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Pure row plan for the Worlds library with locations
// (docs/design/locations-within-worlds.md §5): only top-level worlds get
// cards; a world's places (its section's subtree) render as rows in the
// panel its card opens. No Flutter here — the page consumes
// [planWorldLibrary] and renders; the widget test pins the plan.

import 'package:front_porch_ai/models/world.dart';
import 'package:front_porch_ai/services/world_chain.dart';

enum WorldLibraryFilter { all, modelMade }

class WorldLibrarySection {
  final World root;
  final List<World> places;

  const WorldLibrarySection({required this.root, required this.places});
}

class WorldLibraryPlan {
  final List<WorldLibrarySection> sections;

  final List<World> flat;

  const WorldLibraryPlan({required this.sections, required this.flat});
}

bool _isLocation(World w, Map<String, World> byId) {
  final p = w.parentWorldId;
  return p != null && p.isNotEmpty && byId.containsKey(p);
}

WorldLibraryPlan planWorldLibrary({required List<World> worlds, required WorldLibraryFilter filter}) {
  final byId = {for (final w in worlds) w.id: w};
  final locations = worlds.where((w) => _isLocation(w, byId)).toList();
  final byParent = <String, List<World>>{};
  for (final w in locations) {
    byParent.putIfAbsent(w.parentWorldId!, () => []).add(w);
  }
  for (final list in byParent.values) {
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  if (filter == WorldLibraryFilter.modelMade) {
    return WorldLibraryPlan(sections: const [], flat: worlds.where((w) => w.isModelMade).toList());
  }

  final sections = <WorldLibrarySection>[];
  final flat = <World>[];
  for (final w in worlds) {
    if (_isLocation(w, byId)) continue; // children render inside sections
    final subtree = _subtreeOf(w.id, byParent);
    if (byParent.containsKey(w.id)) {
      sections.add(WorldLibrarySection(root: w, places: subtree));
    } else {
      flat.add(w);
    }
  }
  final placed = {for (final s in sections) s.root.id, for (final p in sections.expand((s) => s.places)) p.id};
  return WorldLibraryPlan(
    sections: sections,
    flat: [
      ...flat,
      for (final w in worlds)
        if (_isLocation(w, byId) && !placed.contains(w.id)) w,
    ],
  );
}

List<World> _subtreeOf(String rootId, Map<String, List<World>> byParent) {
  final out = <World>[];
  void walk(String id) {
    for (final child in byParent[id] ?? const <World>[]) {
      out.add(child);
      walk(child.id);
    }
  }

  walk(rootId);
  return out;
}

List<World> libraryDisplayOrder(List<World> worlds) {
  final byId = {for (final w in worlds) w.id: w};
  final byParent = <String, List<World>>{};
  final roots = <World>[];
  for (final w in worlds) {
    if (_isLocation(w, byId)) {
      byParent.putIfAbsent(w.parentWorldId!, () => []).add(w);
    } else {
      roots.add(w);
    }
  }
  for (final list in byParent.values) {
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }
  final out = <World>[];
  for (final r in roots) {
    out.add(r);
    out.addAll(_subtreeOf(r.id, byParent));
  }
  final seen = {for (final w in out) w.id};
  out.addAll([
    for (final w in worlds)
      if (!seen.contains(w.id)) w,
  ]);
  return out;
}

int topLevelWorldCount(List<World> worlds) {
  final byId = {for (final w in worlds) w.id: w};
  return worlds.where((w) => !_isLocation(w, byId)).length;
}

int placeDepthUnder(String rootId, World place, World? Function(String) byId) {
  var depth = 1;
  var cur = place;
  final seen = <String>{cur.id};
  while (cur.parentWorldId != null && cur.parentWorldId != rootId) {
    final parent = byId(cur.parentWorldId!);
    if (parent == null || !seen.add(parent.id)) break;
    cur = parent;
    depth++;
  }
  return depth;
}

int placesUnder(String rootId, List<World> worlds) {
  final byId = {for (final w in worlds) w.id: w};
  return worlds
      .where((w) => w.parentWorldId != null && byId[w.parentWorldId] != null)
      .where((w) => byId[w.parentWorldId]!.id == rootId)
      .length;
}

({bool linked, World? linkedAt}) linkStateOf(List<String> refs, World world, List<World> all) {
  final resolve = _resolverFor(all);
  World? linkedAt;
  var linked = false;
  for (final r in refs) {
    if (!refLinksWorld(r, world, resolve, resolve)) continue;
    linked = true;
    final w = resolve(r)!;
    if (w.id != world.id) linkedAt ??= w;
  }
  return (linked: linked, linkedAt: linkedAt);
}

List<String> refsWithoutWorld(List<String> refs, World world, List<World> all) {
  final resolve = _resolverFor(all);
  return [
    for (final r in refs)
      if (!refLinksWorld(r, world, resolve, resolve)) r,
  ];
}

World? Function(String) _resolverFor(List<World> all) {
  final byId = {for (final w in all) w.id: w};
  final byName = {for (final w in all) w.name: w};
  return (ref) => byId[ref] ?? byName[ref];
}

String? linkPickerInsideLine(World world, List<World> all, {World? linkedAt}) {
  final byId = {for (final w in all) w.id: w};
  final n = placesUnder(world.id, all);
  if (n == 0) return null;
  final count = n == 1 ? '1 place inside' : '$n places inside';
  if (linkedAt != null) return '$count · linked at ${linkedAt.name}';
  final start = startingPlaceOf(world, (id) => byId[id]);
  return start.id == world.id ? count : '$count · chats start at ${start.name}';
}
