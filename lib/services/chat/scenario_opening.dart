// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../../models/models.dart';
import 'doors/turn/scenario_prompt.dart';
import 'scenario_speech.dart';

const openingChoicesKey = 'scenario_opening_voices';
const _alternatesKey = 'scenario_alternate_voices';

/// The portable card indexes the authored greeting. Chat indexes the actual
/// greeting after resolving the player's name and other Scenario macros.
/// A match requires the same structure and the same resolved quote.
class ScenarioOpening {
  ScenarioOpening(String source, this.snapshot, this.name, this.player) : raw = _visible(source) {
    text = _visible(_expand(source));
    if (raw == text || raw.length > 65536 || text.length > 65536) return;
    final before = _dialogue(raw);
    final after = _dialogue(text);
    if (before.length != after.length) return;
    for (var i = 0; i < after.length; i++) {
      if (_expand(before[i].text) == after[i].text) {
        _resolved[before[i].key] = after[i].key;
      }
    }
  }

  final ScenarioCardSnapshot snapshot;
  final String name, player, raw;
  late final String text;
  final _resolved = <String, String>{};

  String _expand(String value) => resolveScenarioText(value, snapshot, cardName: name, playerName: player, setting: snapshot.setting);
  static String _visible(String value) => ChatMessage(text: value, isUser: false, sender: '').displayText;
  static List<Dialogue> _dialogue(String value) => planScenarioSpeech(value, const ScenarioCast(), available: const []).dialogue;

  ScenarioCast _translate(ScenarioCast input, Map<String, String> keys) {
    if (raw == text || input.opening.isEmpty) return input;
    return ScenarioCast(
      mode: input.mode,
      roles: input.roles,
      opening: {
        for (final e in input.opening.entries)
          if (keys[e.key] case final id?) id: e.value,
      },
    );
  }

  String authoredKey(String resolved) => _resolved.entries.where((entry) => entry.value == resolved).firstOrNull?.key ?? resolved;
  ScenarioCast forChat(ScenarioCast input) => _translate(input, _resolved);
  ScenarioCast forCard(ScenarioCast input) => _translate(input, {for (final e in _resolved.entries) e.value: e.key});
}

Map<String, dynamic>? castGreeting(ScenarioCardSnapshot? snapshot, CharacterCard? card, String player) {
  final metadata = scenarioOpeningMetadata(snapshot);
  if (snapshot == null || card == null || snapshot.preset.opening.isEmpty) return metadata;
  final bound = ScenarioOpening(card.firstMessage, snapshot, card.name, player).forChat(snapshot.preset);
  return {...?metadata, openingChoicesKey: bound.opening};
}

/// Greeting selection replaces the row instead of changing its swipe index.
/// Carry only the audio choices across that replacement.
Map<String, dynamic> selectGreetingVoices(ChatMessage old, int from, int to) {
  final metadata = old.activeMetadata;
  final stash = metadata?[_alternatesKey];
  final variants = <String, dynamic>{if (stash is Map<String, dynamic>) ...stash};
  final picks = metadata?[castChoicesKey];
  if (picks == null) {
    variants.remove('$from');
  } else {
    variants['$from'] = picks;
  }
  final restored = variants.remove('$to');
  return {
    if (variants.isNotEmpty) _alternatesKey: variants,
    if (restored != null) castChoicesKey: restored,
    if (metadata?[openingChoicesKey] != null) openingChoicesKey: metadata![openingChoicesKey],
  };
}

/// Editing a card's greeting can leave selections pointing into older prose.
void pruneCastOpening(CharacterCard card) {
  final cast = card.voiceCast;
  if (cast.opening.isEmpty) return;
  final visible = ChatMessage(text: card.firstMessage, isUser: false, sender: '').displayText;
  final valid = planScenarioSpeech(visible, const ScenarioCast(), available: const []).dialogue.map((line) => line.key).toSet();
  if (cast.opening.keys.every(valid.contains)) return;
  card.voiceCast = ScenarioCast(
    mode: cast.mode,
    roles: cast.roles,
    opening: {
      for (final entry in cast.opening.entries)
        if (valid.contains(entry.key)) entry.key: entry.value,
    },
  );
}
