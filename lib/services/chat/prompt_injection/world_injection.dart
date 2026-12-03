// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// World description injection — makes a world a *place* the character inhabits.
// Budget-capped; only worlds with injectDescription == true contribute.

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/world_chain.dart';

const int kWorldInjectionMaxChars = 600;

String? atmosphereLine(WorldAtmosphere a) => switch (a) {
  WorldAtmosphere.breathable => null,
  WorldAtmosphere.thin =>
    'The air is thin — unassisted breathing is labored, and real exertion '
        'needs masks or acclimatization.',
  WorldAtmosphere.unbreathable =>
    'The air is unbreathable — no one steps outside unsealed; the airlock '
        'is a ritual, not a door.',
  WorldAtmosphere.hostile =>
    'The air itself is hostile — exposure damages skin and equipment, and '
        'time outside is rationed and urgent.',
};

String? gravityLine(WorldGravity g) => switch (g) {
  WorldGravity.earth => null,
  WorldGravity.low =>
    'Gravity is low — bounding strides come easy, and dropped things fall '
        'lazily.',
  WorldGravity.high => 'Gravity is high — every limb is heavy, and effort taxes twice as fast.',
  WorldGravity.micro =>
    'There is almost no gravity — nothing stays down; people float, tether, '
        'and drift.',
};

String buildWorldInjection(List<World> worlds) {
  final parts = <String>[];
  var used = 0;
  final traitsLive = worlds.isEmpty || worlds.last.climateEnabled;
  final authors = _traitAuthors(worlds);
  for (final w in worlds) {
    final desc = w.injectDescription ? w.description.trim() : '';
    final traits = traitsLive && authors.contains(w)
        ? [atmosphereLine(w.atmosphere), gravityLine(w.gravity)].nonNulls.join(' ')
        : '';
    if (desc.isEmpty && traits.isEmpty) continue;
    final header = w.name.trim().isEmpty ? 'This place' : w.name.trim();
    final body = [if (desc.isNotEmpty) desc, if (traits.isNotEmpty) traits].join(' ');
    final block = '$header: $body';
    if (used + block.length > kWorldInjectionMaxChars) {
      final remain = kWorldInjectionMaxChars - used;
      if (remain < 40) break;
      final descBudget = remain - traits.length - header.length - 2;
      if (traits.isNotEmpty && descBudget > 0 && desc.isNotEmpty) {
        final cut = desc.length > descBudget ? desc.substring(0, descBudget).trimRight() : desc;
        parts.add('$header: $cut $traits');
      } else if (traits.isNotEmpty && remain >= traits.length + header.length) {
        parts.add('$header: $traits');
      } else {
        parts.add(block.substring(0, remain).trimRight());
      }
      break;
    }
    parts.add(block);
    used += block.length + 1;
  }
  if (parts.isEmpty) return '';
  return 'Setting — where you are:\n${parts.join('\n')}';
}

Set<World> _traitAuthors(List<World> worlds) {
  final authors = Set<World>.identity();
  var start = 0;
  for (var i = 0; i < worlds.length; i++) {
    final parent = worlds[i].parentWorldId;
    final linked = i + 1 < worlds.length && parent != null && parent.isNotEmpty && parent == worlds[i + 1].id;
    if (linked) continue;
    final author = climateAuthorOf(worlds.sublist(start, i + 1));
    if (author != null) authors.add(author);
    start = i + 1;
  }
  return authors;
}
