// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../../models/models.dart';
import 'doors/turn/scenario_prompt.dart';
import 'scenario_speech.dart';

const openingChoicesKey = 'scenario_opening_voices';
const _alternatesKey = 'scenario_alternate_voices';

/// Card keys use the expanded greeting with a neutral player name. This keeps
/// labels like "{{char}}:" and dialogue inserted by card fields selectable.
/// Map positions independently so repeated quotes never swap assignments.
class ScenarioOpening {
  ScenarioOpening(String source, this.snapshot, this.name, this.player) {
    text = _visible(_expand(source, player));
    raw = player == 'User' ? text : _visible(_expand(source, 'User'));
    if (raw == text || raw.length > 65536 || text.length > 65536) return;

    // Mark just the player substitutions. A literal "User" in authored prose
    // must never be replaced. The marker and neutral name have equal length.
    const marker = '\u0000usr';
    final template = _visible(_expand(source, marker));
    if (template.replaceAll(marker, 'User') != raw || template.replaceAll(marker, player) != text) return;
    final targets = {for (final line in _dialogue(text)) _start(line): line};
    var cursor = 0, offset = 0;
    for (final line in _dialogue(raw)) {
      final start = _start(line);
      offset += template.substring(cursor, start).replaceAll(marker, player).length;
      cursor = start + line.text.length;
      final body = template.substring(start, cursor).replaceAll(marker, player);
      final target = targets[offset];
      if (target != null && target.text == body) _resolved[line.key] = target.key;
      offset += body.length;
    }
  }

  final ScenarioCardSnapshot snapshot;
  final String name, player;
  late final String raw, text;
  final _resolved = <String, String>{};

  int _start(Dialogue line) => int.parse(line.key.split(':').first);
  String _expand(String value, String asPlayer) =>
      resolveScenarioText(value, snapshot, cardName: name, playerName: asPlayer, setting: snapshot.setting);
  static String _visible(String value) => ChatMessage(text: value, isUser: false, sender: '').displayText;
  static List<Dialogue> _dialogue(String value) => planScenarioSpeech(value, const ScenarioCast(), available: const []).dialogue;

  ScenarioCast _translate(ScenarioCast input, Map<String, String> keys) {
    if (raw == text || input.opening.isEmpty) return input;
    return ScenarioCast(mode: input.mode, roles: input.roles, opening: {for (final e in input.opening.entries) ?keys[e.key]: e.value});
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
  return {if (variants.isNotEmpty) _alternatesKey: variants, castChoicesKey: ?restored, openingChoicesKey: ?metadata?[openingChoicesKey]};
}

/// Editing a card's greeting can leave selections pointing into older prose.
/// When merging edits, discard only selections the editor already knew
/// about. A newer correction belongs to another version of the opening.
void pruneCastOpening(CharacterCard card, {Map<String, String>? previous}) {
  final cast = card.voiceCast;
  if (cast.opening.isEmpty) return;
  final snapshot = ScenarioCardSnapshot(setting: card.scenario, rules: '', description: card.description, personality: card.personality, examples: '');
  final visible = ScenarioOpening(card.firstMessage, snapshot, card.name, 'User').text;
  final valid = planScenarioSpeech(visible, const ScenarioCast(), available: const []).dialogue.map((line) => line.key).toSet();
  if (cast.opening.keys.every(valid.contains)) return;
  if (previous != null && cast.opening.entries.any((e) => !valid.contains(e.key) && previous[e.key] != e.value)) {
    throw StateError('The opening changed. Reopen the editor before correcting its voices.');
  }
  card.voiceCast = ScenarioCast(
    mode: cast.mode,
    roles: cast.roles,
    opening: {
      for (final entry in cast.opening.entries)
        if (valid.contains(entry.key)) entry.key: entry.value,
    },
  );
}
