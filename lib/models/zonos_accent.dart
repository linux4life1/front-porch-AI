// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'character_card.dart';

enum ZonosAccentKind {
  irish('Irish'),
  australian('Australian');

  const ZonosAccentKind(this.label);
  final String label;
}

typedef ZonosAccent = ({ZonosAccentKind kind, double strength});

const zonosAccentStrengths = [1.5, 2.0, 2.5, 3.0];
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
    // Group rows treat null as "leave the stored extensions alone".
    rawExtensions = extensions;
  }
}
