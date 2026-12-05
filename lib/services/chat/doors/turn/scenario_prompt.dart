// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/llm_eval_engine/eval_window.dart'
    show stripEvalThinkBlocks;
import 'package:front_porch_ai/services/chat/doors/turn/scenario_continue.dart';
import 'package:front_porch_ai/utils/output_sanitizer_regex.dart';
import 'package:front_porch_ai/utils/think_tags.dart';

const scenarioRole =
    'Facilitate the scenario as an offstage narrator. The card title names '
    'the experience, not a person. Narrate observable events involving the '
    'environment and incidental NPCs. When the player chooses a setting, '
    'describe that setting with the player offstage. When the player acts, '
    'start with the response from the world. The player writes all of their '
    'own actions, dialogue, thoughts, and feelings. Their location, '
    'appearance, and belongings stay unknown unless they specify them. '
    'Use third-person narration by default and address the player directly '
    'in NPC dialogue or an open question. Use readable prose or the card’s '
    'requested format. Ask for a premise when the opening needs one.';

const scenarioLookupUnavailable =
    'Lookups are unavailable for Scenario replies.';

const scenarioGroupRole =
    ' Other named chat participants have their own turns. Leave their words '
    'and decisions to them, too.';

const scenarioReplyCue =
    '\n[Write the next beat from the world’s point of view. Make an object, '
    'place, or NPC from this scene the subject of the first sentence. Show '
    'what changes in the setting. Show the consequences of the last player '
    'turn without retelling it. When the player only chooses a setting, show '
    'that place before the player enters. Leave the player’s location, '
    'possessions, and knowledge unspecified unless the player established '
    'them. Leave their next action open. Write only the scene.]';

const _continueScene =
    'Extend the preceding narrator reply with only new scene prose. Keep its '
    'style. Resume an unfinished sentence at the next word. Continue a world '
    'event or make a nearby object, '
    'sound, or incidental NPC the subject of the next sentence. Only the '
    'world and NPCs act in this continuation. If an NPC asked a question, '
    'describe what else happens while they wait for the player to reply.';

const _finishSentence =
    'Extend the preceding narrator reply with only new scene prose. Keep its '
    'style. Finish an unfinished sentence with what its subject does, then end '
    'the sentence. Keep the focus on an object, event, or NPC already in the '
    'scene. Leave the player’s attention, reactions, and choices to the '
    'player. If an NPC asked a question, describe what happens while they '
    'wait for an answer.';

const _finishAfterArticle =
    'Finish the narrator’s last sentence with only the missing words. '
    'It ends with an article. Start with a noun or adjective for the '
    'existing object named by that article, then finish the sentence. '
    'Keep the player offstage.';

const _finishSubjectAfterArticle =
    'Finish the narrator’s last sentence with only the missing words. '
    'The last article begins its subject. Name an object or NPC already '
    'in the scene, then say what it does to finish the sentence. '
    'Keep the player offstage.';

String _finishEnvironmentalEffect(String clause, String subject) =>
    'Finish the narrator’s last sentence. The final pronoun refers to '
    'the $subject. Keep every participant offstage.\n\n'
    'Unfinished sentence: $clause\n\n'
    'Start with a verb, then name what the $subject affects in the '
    'setting. Write the missing phrase and end it with a period.';

String scenarioContinueRequest(String seed) {
  final clause = lastUnfinishedScenarioClause(seed);
  if (clause == null || scenarioClauseIsComplete(clause)) return _continueScene;
  final subject = scenarioEnvironmentalAntecedent(clause);
  if (subject != null) return _finishEnvironmentalEffect(clause, subject);
  if (scenarioClauseStartsSubject(clause)) return _finishSubjectAfterArticle;
  return scenarioClauseEndsWithArticle(clause)
      ? _finishAfterArticle
      : _finishSentence;
}

String scenarioContinueRetryRequest(String seed) {
  final clause = lastUnfinishedScenarioClause(seed);
  if (clause == null || scenarioClauseIsComplete(clause)) {
    return scenarioReplyRetryRequest;
  }
  final subject = scenarioEnvironmentalAntecedent(clause);
  if (subject != null) return _finishEnvironmentalEffect(clause, subject);
  if (scenarioClauseStartsSubject(clause)) {
    return 'Continue this unfinished sentence: “$clause” '
        '$_finishSubjectAfterArticle';
  }
  if (scenarioClauseEndsWithArticle(clause)) {
    return 'Complete this unfinished phrase: “$clause” '
        'The article is already written. Start with the missing noun or '
        'adjective and write only the new words needed to finish the '
        'sentence. Describe the world and keep the player offstage.';
  }
  return 'Finish only the unfinished narrator sentence. Complete the '
      'action of its existing subject with a change in the setting. Leave '
      'the player offstage. Begin at the next word, without an ellipsis '
      'or a new subject. Output only the words needed to finish it.';
}

List<Map<String, Object>>? scenarioContinueMessages(
  String prompt,
  String? seed, {
  String? instruction,
}) {
  if (seed == null) return null;
  final request = instruction ?? scenarioContinueRequest(seed);
  if (seed.isEmpty) {
    return [
      {'role': 'user', 'content': '$prompt\n$request'},
    ];
  }
  // This is the narrator's existing turn. Keeping it in the assistant role
  // lets the last user-role message be the Continue request, rather than
  // inviting the model to reply again to the player's last action.
  return [
    {'role': 'user', 'content': prompt},
    {'role': 'assistant', 'content': seed},
    {'role': 'user', 'content': request},
  ];
}

/// Completions-only endpoints cannot carry the assistant role separately.
String scenarioContinueTextPrompt(
  String prompt,
  String? seed, {
  String? instruction,
}) {
  if (seed == null) return prompt;
  final previous = seed.isEmpty ? '' : '\n[Narrator’s reply]\n$seed';
  return '$prompt$previous\n[Continue]\n${instruction ?? scenarioContinueRequest(seed)}';
}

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

enum ScenarioContinueRejection { playerTurn, sentenceRestart }

typedef ScreenedScenario = ({
  String text,
  ScenarioContinueRejection? rejection,
});

const scenarioReplyRetryRequest =
    'Write one new sentence about an existing object in the setting. '
    'Start with that object and show how it changes on its own. '
    'Keep every participant offstage. Output only that sentence.';

ScreenedScenario screenScenarioReply(
  String draft, {
  required String playerName,
  List<OutputSanitizerRule>? rules,
}) {
  final proposed = rules == null
      ? closeOpenThink(draft)
      : sanitizeScenarioReply(draft, rules);
  final visible = stripThinkTags(proposed);
  final accepted = preserveScenarioContinueAgency(
    '',
    visible,
    playerName: playerName,
  );
  if (accepted.trimRight() == visible.trimRight()) {
    return (text: proposed, rejection: null);
  }
  final text = accepted.trim().isEmpty
      ? ''
      : [
          ..._scenarioThought.allMatches(proposed).map((m) => m[0]!),
          accepted,
        ].join('\n');
  return (text: text, rejection: ScenarioContinueRejection.playerTurn);
}

/// Screen the same sanitized draft for the retry decision and publication.
ScreenedScenario screenScenarioContinuation(
  String savedPrefix,
  String draft, {
  required String playerName,
  List<OutputSanitizerRule>? rules,
}) {
  final prefix = stripThinkTags(savedPrefix);
  final prose = scenarioContinuationProse(draft);
  final fragment = stripScenarioContinueEcho(prefix, prose);
  if (fragment.trim().isEmpty && prose.trim().isNotEmpty) {
    return (text: '', rejection: ScenarioContinueRejection.sentenceRestart);
  }
  final proposed = stripContinuationMark(
    prefix,
    rules == null ? fragment : sanitizeScenarioReply(fragment, rules),
  );
  final needsPeriod = scenarioNeedsSentenceBreak(prefix, proposed);
  final narrationPrefix = needsPeriod ? '${prefix.trimRight()}.' : prefix;
  if (restartsAfterDanglingClause(narrationPrefix, proposed)) {
    return (text: '', rejection: ScenarioContinueRejection.sentenceRestart);
  }
  final text = preserveScenarioContinueAgency(
    narrationPrefix,
    proposed,
    playerName: playerName,
  );
  return (
    text: needsPeriod && text.trim().isNotEmpty ? '. ${text.trimLeft()}' : text,
    rejection: text.trimRight() != proposed.trimRight()
        ? ScenarioContinueRejection.playerTurn
        : null,
  );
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
