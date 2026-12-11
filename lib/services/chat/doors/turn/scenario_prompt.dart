// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/continue_glue.dart';
import 'package:front_porch_ai/services/chat/llm_eval_engine/eval_window.dart'
    show stripEvalThinkBlocks;
import 'package:front_porch_ai/utils/output_sanitizer_regex.dart';
import 'package:front_porch_ai/utils/think_tags.dart';

const scenarioLookupUnavailable =
    'Lookups are unavailable for Scenario replies.';

const scenarioContinueRequest =
    'Continue the preceding reply. Return only new text.';

List<Map<String, Object>>? scenarioContinueMessages(
  String prompt,
  String? seed,
) {
  if (seed == null) return null;
  if (seed.isEmpty) {
    return [
      {'role': 'user', 'content': '$prompt\n$scenarioContinueRequest'},
    ];
  }
  // This is the narrator's existing turn. Keeping it in the assistant role
  // lets the last user-role message be the Continue request, rather than
  // inviting the model to reply again to the player's last action.
  return [
    {'role': 'user', 'content': prompt},
    {'role': 'assistant', 'content': seed},
    {'role': 'user', 'content': scenarioContinueRequest},
  ];
}

/// Completions-only endpoints cannot carry the assistant role separately.
String scenarioContinueTextPrompt(String prompt, String? seed) {
  if (seed == null) return prompt;
  final previous = seed.isEmpty ? '' : '\n[Narrator’s reply]\n$seed';
  return '$prompt$previous\n[Continue]\n$scenarioContinueRequest';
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

final _continuedReplyBoundary = RegExp(r'^[\s—-]|^$');

String scenarioContinuationFragment(String visiblePrefix, String draft) {
  final prose = scenarioContinuationProse(draft);
  // If the model echoes the saved reply verbatim, append only the new prose.
  if (visiblePrefix.isEmpty || !prose.startsWith(visiblePrefix)) return prose;
  final remainder = prose.substring(visiblePrefix.length);
  return _continuedReplyBoundary.hasMatch(remainder) ||
          startsWithContinuationPunctuation(remainder) ||
          endsWithUnspacedSentence(visiblePrefix)
      ? remainder
      : prose;
}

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
