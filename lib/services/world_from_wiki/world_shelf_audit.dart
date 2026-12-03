// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The shelf review: does the scout's shelf read as a WORLD (era, places,
// factions, events, powers, then a few people) or as a cast list? Plain
// rules the runner checks before it asks the model to revise once.

import 'world_craft_mechanics.dart';
import 'world_from_wiki_depth.dart';
import 'world_places.dart';

const int kWorldShelfBackboneMin = 4;

const int kWorldShelfJudgeFrom = 12;

class WorldShelfAudit {
  const WorldShelfAudit(this.problems);

  final List<String> problems;

  bool get ok => problems.isEmpty;
}

WorldShelfAudit auditWorldShelf(
  List<WorldProposedCard> cards, {
  required List<WorldProposedPlace> places,
  required bool tagged,
}) {
  final problems = <String>[];
  if (cards.length < kWorldShelfJudgeFrom) return WorldShelfAudit(problems);
  final eras = cards.where((c) => c.role == WorldCraftRole.era).length;
  if (eras == 0) problems.add("no era card for the premise's time");
  if (eras > 1) problems.add('$eras era cards; a world has one');
  final kinded = cards.where((c) => c.kind.isNotEmpty).length;
  if (kinded * 2 >= cards.length) {
    final backbone = cards.where((c) => c.kind == 'place' || c.kind == 'faction').length;
    if (backbone < kWorldShelfBackboneMin) {
      problems.add(
        'only $backbone place or faction cards; a world needs its settings '
        'and the powers that be',
      );
    }
    if (tagged && places.isEmpty && cards.any((c) => c.kind == 'place')) {
      problems.add(
        'the index carries tags and the shelf has place cards, but no '
        'places were named in the places list',
      );
    }
  } else {
    problems.add('cards carry no kind; set kind on every card');
  }
  return WorldShelfAudit(problems);
}

const List<String> kWorldPlaceTagWords = [
  'location',
  'place',
  'city',
  'town',
  'realm',
  'world',
  'region',
  'nation',
  'district',
  'fortress',
  'palace',
  'castle',
  'kingdom',
  'village',
  'island',
];

const List<String> kWorldPersonTagWords = ['character', 'people'];

const int kWorldGapCandidateMax = 12;

const int kWorldGapPlaceRank = 60;

class WorldCoverageGap {
  const WorldCoverageGap({required this.kind, required this.name, required this.candidates, this.place});

  final String kind;
  final String name;
  final List<String> candidates;
  final String? place;

  @override
  String toString() => '$kind:$name (${candidates.length})';
}

bool _tagsSay(List<String> tags, List<String> words) => tags.any((t) => words.any((w) => t.toLowerCase().contains(w)));

bool _tagsName(List<String> tags, String name) {
  final n = name.trim().toLowerCase();
  return tags.any((t) => t.trim().toLowerCase() == n);
}

List<WorldCoverageGap> auditWorldCoverage({
  required List<WorldProposedCard> cards,
  required List<WorldProposedPlace> places,
  required List<String> titles,
  required Map<String, List<String>> tags,
  required WorldWikiDepth depth,
}) {
  final onShelf = {
    for (final c in cards) c.name.trim().toLowerCase(),
    for (final c in cards)
      for (final s in c.sourceTitles) s.trim().toLowerCase(),
    for (final p in places) p.key,
  };
  final taken = <String>{};
  final gaps = <WorldCoverageGap>[];
  List<String> pick(Iterable<String> from, {int max = kWorldGapCandidateMax}) {
    final out = <String>[];
    for (final t in from) {
      final k = t.toLowerCase();
      if (onShelf.contains(k) || taken.contains(k)) continue;
      out.add(t);
      taken.add(k);
      if (out.length >= max) break;
    }
    return out;
  }

  final topPlaces = pick(
    titles.take(kWorldGapPlaceRank).where((t) => _tagsSay(tags[t] ?? const [], kWorldPlaceTagWords)),
    max: 8,
  );
  if (topPlaces.isNotEmpty) {
    gaps.add(WorldCoverageGap(kind: 'place', name: 'places', candidates: topPlaces));
  }

  for (final f in cards.where((c) => c.kind == 'faction' && depth.memberCards)) {
    final members = pick(
      titles.where(
        (t) => _tagsName(tags[t] ?? const [], f.name) && _tagsSay(tags[t] ?? const [], kWorldPersonTagWords),
      ),
    );
    if (members.length >= 2) {
      gaps.add(
        WorldCoverageGap(kind: 'faction', name: f.name, candidates: members, place: f.place.isEmpty ? null : f.place),
      );
    }
  }

  for (final p in places) {
    final inside = cards.where((c) => c.place.trim().toLowerCase() == p.key).length;
    if (inside >= depth.perPlaceMin) continue;
    final residents = pick(titles.where((t) => _tagsName(tags[t] ?? const [], p.name)));
    if (residents.isNotEmpty) {
      gaps.add(WorldCoverageGap(kind: 'thinPlace', name: p.name, candidates: residents, place: p.name));
    }
  }

  final people = pick(
    titles.take(depth.topPeople * 2).where((t) => _tagsSay(tags[t] ?? const [], kWorldPersonTagWords)),
    max: depth.topPeople,
  );
  if (people.isNotEmpty) {
    gaps.add(WorldCoverageGap(kind: 'people', name: 'people', candidates: people));
  }
  return gaps;
}
