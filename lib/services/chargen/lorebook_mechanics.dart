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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chargen/char_macro.dart';

class GeneratedLoreEntry {
  const GeneratedLoreEntry({
    required this.name,
    required this.key,
    required this.content,
    required this.category,
    this.secondary = '',
  });

  final String name;
  final String key;
  final String content;

  final String category;

  final String secondary;
}

const String kAmbientLoreGroup = 'ambient';

const int kAmbientLoreProbability = 75;

const List<String> kLoreCategories = ['premise', 'faction', 'location', 'figure', 'history', 'item', 'custom'];

int loreOrderForCategory(String category) {
  switch (normalizeLoreCategory(category)) {
    case 'premise':
      return 300;
    case 'faction':
      return 200;
    case 'location':
    case 'figure':
    case 'history':
    case 'item':
      return 120;
    case 'custom':
      return 60;
    default:
      return 100;
  }
}

String normalizeLoreCategory(String raw) {
  final c = raw.trim().toLowerCase();
  if (c.isEmpty) return '';
  if (kLoreCategories.contains(c)) return c;
  final words = c.split(RegExp(r'[^a-z0-9]+')).where((w) => w.isNotEmpty).toSet();
  bool hasWord(Set<String> syn) => words.any(syn.contains);
  if (hasWord({'premise', 'setting', 'world', 'backdrop', 'overview'})) {
    return 'premise';
  }
  if (hasWord({'faction', 'order', 'guild', 'organization', 'power', 'group'})) {
    return 'faction';
  }
  if (hasWord({'location', 'place', 'region', 'city', 'realm', 'area'})) {
    return 'location';
  }
  if (hasWord({'figure', 'npc', 'person', 'character', 'individual'})) {
    return 'figure';
  }
  if (hasWord({'history', 'event', 'war', 'past'})) return 'history';
  if (hasWord({'item', 'artifact', 'relic', 'object', 'weapon', 'tech'})) {
    return 'item';
  }
  if (hasWord({'custom', 'rumor', 'ambient', 'legend', 'myth', 'culture'})) {
    return 'custom';
  }
  return '';
}

List<LorebookEntry> assignLoreMechanics(List<GeneratedLoreEntry> generated) {
  final entries = <LorebookEntry>[];
  var anchorUsed = false; // at most ONE always-on premise anchor
  for (final g in generated) {
    if (g.content.trim().isEmpty) continue; // skip empties from a sloppy model
    final category = normalizeLoreCategory(g.category);
    final isAnchor = category == 'premise' && !anchorUsed;
    if (isAnchor) anchorUsed = true;
    final isAmbient = category == 'custom';
    entries.add(
      LorebookEntry(
        name: g.name,
        key: g.key,
        content: fixDynamicMacroBraces(g.content),
        enabled: true,
        constant: isAnchor,
        order: loreOrderForCategory(category),
        secondaryKeys: LorebookEntry.parseKeyList(g.secondary),
        group: isAmbient ? kAmbientLoreGroup : '',
        probability: isAmbient ? kAmbientLoreProbability : 100,
        preventRecursion: isAnchor,
      ),
    );
  }
  return entries;
}

Lorebook? buildSmartLorebook(List<GeneratedLoreEntry> generated) {
  final entries = assignLoreMechanics(generated);
  if (entries.isEmpty) return null;
  return Lorebook(entries: entries, recursiveScanning: true);
}
