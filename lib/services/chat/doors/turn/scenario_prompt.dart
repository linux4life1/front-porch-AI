// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/llm_eval_engine/eval_window.dart'
    show stripEvalThinkBlocks;
import 'package:front_porch_ai/utils/output_sanitizer_regex.dart';
import 'package:front_porch_ai/utils/think_tags.dart';

const scenarioRole =
    'Facilitate the scenario as an offstage narrator. The card title names '
    'the experience, not a person. Give the world and incidental NPCs the '
    'verbs. Describe the setting, what changes, or what NPCs say and do. '
    'A request for a setting establishes the world and leaves the player '
    'offstage. When the player acts, begin after their action and describe '
    'the world’s response. The player alone authors their location, '
    'appearance, possessions, actions, words, '
    'thoughts, and feelings. Leave any unstated details about them unknown '
    'throughout the scene. Address them through observable events, NPC '
    'dialogue, or an open question. Default to third-person narration of '
    'the world. Use readable prose or the card’s requested format. '
    'If the opening needs a premise, ask for it. As a pattern, when the '
    'player rings a bell, describe a reply from the other room. When the '
    'player asks for a seaside town, establish its harbor or streets. '
    'Use the current story for all details.';

const scenarioLookupUnavailable =
    'Lookups are unavailable for Scenario replies.';

const scenarioGroupRole =
    ' Other named chat participants have their own turns. Leave their words '
    'and decisions to them, too.';

const scenarioReplyCue =
    '\n[Write the next scene beat. Start with a place, object, or NPC '
    'in the current setting. Show what it does or what changes. Keep the '
    'player off-camera. Never narrate, repeat, or extend the player’s actions. '
    'Finish at the point where the player can decide what to do. '
    'Return only the scene.]';

String scenarioContinueCue(String partial) =>
    '\n[Extend only the unfinished facilitator reply below. Keep its style. '
    'Continue with what a place, object, or NPC in the current setting '
    'does next. Keep the player off-camera. Return only new text.]\n$partial';

final _cardMacro = RegExp(
  r'\{\{\s*([^{}]+?)\s*\}\}|\{(user|char|character)\}',
  caseSensitive: false,
);

/// These names and authored fields are data. Expansion neither recurses nor
/// receives the macro callbacks that read/write stored character state.
String resolveScenarioText(
  String text,
  ScenarioCardSnapshot scenario, {
  required String cardName,
  required String playerName,
  required String setting,
}) => text.replaceAllMapped(
  _cardMacro,
  (match) => switch ((match[1] ?? match[2])?.toLowerCase()) {
    'user' => playerName,
    'char' || 'character' => cardName,
    'description' => scenario.description,
    'personality' => scenario.personality,
    'scenario' => setting,
    _ => '',
  },
);

List<String> scenarioStops(List<String> configured) => [
  for (final stop in configured.toSet())
    if (stop.isNotEmpty &&
        !const {
          '\nUser:',
          '\n###',
          '\nScenario:',
          '\nSystem:',
          '\n(Note:',
          '\n[Note:',
          '\n{Note:',
        }.contains(stop))
      stop,
];

final _scenarioThinkTag = RegExp(r'</?think>', caseSensitive: false);

String scenarioContinuationProse(String text) => stripEvalThinkBlocks(
  text.replaceAllMapped(_scenarioThinkTag, (match) => match[0]!.toLowerCase()),
);

final _scenarioThought = RegExp(
  r'<think>[\s\S]*?</think>',
  caseSensitive: false,
);

/// The author's rules can rewrite the prose, including literal markup.
/// Keep canonical reasoning spans outside the editable input to the rules.
String sanitizeScenarioReply(String text, List<OutputSanitizerRule> rules) {
  final tagged = closeOpenThink(text);
  final body = stripThinkTags(tagged);
  if (body.isEmpty) return tagged;
  final sanitized = sanitizeOutput(body, rules);
  if (sanitized.trim().isEmpty) return tagged;

  final thoughts = _scenarioThought.allMatches(tagged).map((m) => m[0]!);
  return [...thoughts, sanitized].join('\n');
}

/// Hold just a plausible stop prefix across chunks so the client, renderer,
/// and voice stream all see the same accepted text.
class ScenarioReplyStream {
  ScenarioReplyStream(this.stops);

  final List<String> stops;
  int _sent = 0;

  String _speechTail = '';
  bool _speakingThought = false;

  /// [text] is a new accepted fragment. Keep split thought markers out of
  /// the sentence buffer so its boundaries can't expose reasoning to speech.
  String speechText(String text, {bool done = false}) {
    final pending = _speechTail + text;
    _speechTail = '';
    final lower = pending.toLowerCase();
    final spoken = StringBuffer();
    var start = 0;
    while (start < pending.length) {
      final tag = _speakingThought ? '</think>' : '<think>';
      final end = lower.indexOf(tag, start);
      if (end >= 0) {
        if (!_speakingThought) spoken.write(pending.substring(start, end));
        _speakingThought = !_speakingThought;
        start = end + tag.length;
        continue;
      }
      var stableEnd = pending.length;
      if (!done) {
        final maxPartial = (tag.length - 1).clamp(0, stableEnd - start);
        for (var length = maxPartial; length > 0; length--) {
          if (!lower.endsWith(tag.substring(0, length))) continue;
          stableEnd -= length;
          _speechTail = pending.substring(stableEnd);
          break;
        }
      }
      if (!_speakingThought) spoken.write(pending.substring(start, stableEnd));
      break;
    }
    return spoken.toString();
  }

  String take(String text, {bool done = false}) {
    var held = 0;
    if (!done) {
      for (final stop in stops) {
        var size = (stop.length - 1).clamp(0, text.length);
        while (size > held) {
          if (text.endsWith(stop.substring(0, size))) {
            held = size;
            break;
          }
          size--;
        }
      }
    }
    final end = text.length - held;
    if (_sent >= end) return '';
    final next = text.substring(_sent, end);
    _sent = end;
    return next;
  }
}
