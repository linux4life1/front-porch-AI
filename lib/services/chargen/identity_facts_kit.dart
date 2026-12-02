// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The identity facts pass's boons and bogies. The model names each one
// and how far along this character already is. A kit cannot seed Master,
// so that word is stored as Skilled.

import 'package:front_porch_ai/models/character/trait_kit.dart';
import 'package:front_porch_ai/services/chargen/porch_life_identity.dart'
    show cutAtWord;

/// [boons] and [bogies] as the model sent them: `{text, tier}` objects,
/// or `"Skilled: …"`. A bare phrase, with no tier, is Novice. At most 3
/// bogies, then the 6-entry budget. A phrase with `{{char}}` or
/// `{{user}}` is dropped.
List<TraitKitEntry> traitKitFromFactLists(Object? boons, Object? bogies) {
  final rows = <Map<String, String>>[];
  void add(Object? raw, String kind) {
    if (raw is! List) return;
    for (final item in raw) {
      final phrase = _phrase(item);
      if (phrase == null) continue;
      rows.add({'kind': kind, 'text': phrase.$1, 'tier': phrase.$2});
    }
  }

  add(boons, TraitKitEntry.kindBoon);
  add(bogies, TraitKitEntry.kindBogey);
  final parsed = TraitKitEntry.parse(rows);
  final out = <TraitKitEntry>[];
  var bogiesKept = 0;
  for (final e in parsed) {
    if (e.isBogey) {
      if (bogiesKept >= 3) continue;
      bogiesKept++;
    }
    out.add(e);
    if (out.length >= TraitKitEntry.maxEntries) break;
  }
  return List.unmodifiable(out);
}

/// Text and wire tier. Master is stored as Skilled.
(String, String)? _phrase(Object? item) {
  String? text;
  Object? tier;
  if (item is Map) {
    text = item['text']?.toString();
    tier = item['tier'];
  } else if (item is String) {
    final lead = RegExp(
      '^(novice|skilled|master|emerging|developing|established)'
      r'\s*[:\-–—]\s*(.+)$',
      caseSensitive: false,
    ).firstMatch(item.trim());
    if (lead != null) {
      tier = lead.group(1);
      text = lead.group(2);
    } else {
      text = item;
    }
  }
  if (text == null) return null;
  var cleaned = text.trim();
  if (cleaned.isEmpty ||
      cleaned.contains('{{user}}') ||
      cleaned.contains('{{char}}')) {
    return null;
  }
  cleaned = cutAtWord(cleaned, TraitKitEntry.maxTextChars);
  if (cleaned.isEmpty) return null;
  final name = tier is String ? tier.trim().toLowerCase() : '';
  final wire =
      name == 'skilled' ||
          name == 'developing' ||
          name == 'master' ||
          name == 'established'
      ? TraitKitEntry.tierDeveloping
      : TraitKitEntry.tierEmerging;
  return (cleaned, wire);
}
