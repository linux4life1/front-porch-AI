// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'character_card.dart';

enum ZonosAccentKind {
  irish('Irish', 'accents_en.irish'),
  australian('Australian', 'accents_en.australian'),
  american('American', 'accents_en.american'),
  british('British (England)', 'accents_en.british'),
  indian('Indian English', 'accents_en.indian'),
  scottish('Scottish', 'accents_en.scottish'),
  welsh('Welsh', 'accents_en.welsh'),
  hin('Hindi-accented English', 'accents_l1.hin'),
  spa('Spanish-accented English', 'accents_l1.spa'),
  fra('French-accented English', 'accents_l1.fra'),
  por('Portuguese-accented English', 'accents_l1.por'),
  deu('German-accented English', 'accents_l1.deu'),
  vie('Vietnamese-accented English', 'accents_l1.vie'),
  pol('Polish-accented English', 'accents_l1.pol');

  const ZonosAccentKind(this.label, this.nativeId);
  final String nativeId;

  // Start gently with the first-language directions. Larger shifts can cut
  // a line short on some reference voices.
  double get defaultStrength => nativeId.startsWith('accents_l1.') ? 0.5 : 1.5;
  final String label;
}

typedef ZonosAccent = ({ZonosAccentKind kind, double strength});

/// A null accent edit preserves the latest value. An explicit Off still
/// compares the author's baseline before clearing the stored preference.
typedef ReviewVoiceEdit = ({CharacterCard? original, String? baseline, bool useCurrent, ({ZonosAccent? baseline})? accentEdit});

const zonosEngineId = 'zonos3';
const zonosAccentStrengths = [0.5, 1.0, 1.5, 2.0, 2.5, 3.0];
const zonosAccentExtension = 'front_porch_zonos_voice';
const zonosPreviewLine = 'I left the keys beside the radio, if you need to get back inside.';

ZonosAccent? decodeZonosAccent(Object? raw) {
  if (raw is! Map || raw['strength'] is! num) return null;
  final strength = (raw['strength'] as num).toDouble();
  if (!zonosAccentStrengths.contains(strength)) return null;
  for (final kind in ZonosAccentKind.values) {
    if (kind.name == raw['id']) return (kind: kind, strength: strength);
  }
  return null;
}

Map<String, Object>? encodeZonosAccent(ZonosAccent? accent) => accent == null ? null : {'id': accent.kind.name, 'strength': accent.strength};

extension CharacterZonosAccent on CharacterCard {
  ZonosAccent? get zonosAccent {
    final stored = rawExtensions?[zonosAccentExtension];
    return stored is Map && stored['version'] == 1 ? decodeZonosAccent(stored['accent']) : null;
  }

  set zonosAccent(ZonosAccent? value) {
    // Group rows treat null as "leave the stored extensions alone".
    rawExtensions = withZonosAccent(rawExtensions, value);
  }
}

Map<String, dynamic> withZonosAccent(Map<String, dynamic>? rawExtensions, ZonosAccent? value) {
  final extensions = Map<String, dynamic>.of(rawExtensions ?? {});
  final existing = extensions[zonosAccentExtension];
  final voice = existing is Map && existing['version'] == 1 ? Map<dynamic, dynamic>.of(existing) : <dynamic, dynamic>{'version': 1};
  if (value == null) {
    voice.remove('accent');
  } else {
    voice['accent'] = encodeZonosAccent(value);
  }
  if (voice.length == 1) {
    extensions.remove(zonosAccentExtension);
  } else {
    extensions[zonosAccentExtension] = voice;
  }
  return extensions;
}

Map<String, dynamic>? groupZonosExtensions(CharacterCard card, String id, Map<String, ZonosAccent?> picks) =>
    picks.containsKey(id) ? withZonosAccent(card.rawExtensions, picks[id]) : card.rawExtensions;

/// A public card exposes an opaque voice assignment and typed steering only.
Map<String, dynamic> publicZonosCard(Map<String, dynamic> card) {
  final clean = Map<String, dynamic>.of(card);
  final raw = card['extensions'];
  if (raw is Map && raw.containsKey(zonosAccentExtension)) {
    final extensions = Map<String, dynamic>.from(raw);
    final stored = extensions.remove(zonosAccentExtension);
    final accent = stored is Map && stored['version'] == 1 ? decodeZonosAccent(stored['accent']) : null;
    if (accent != null) extensions[zonosAccentExtension] = {'version': 1, 'accent': encodeZonosAccent(accent)};
    clean['extensions'] = extensions;
  }
  for (final key in const ['members', 'raw_member_data']) {
    final members = card[key];
    if (members is List) {
      clean[key] = [for (final row in members) row is Map<String, dynamic> ? publicZonosCard(row) : row];
    }
  }
  return clean;
}
