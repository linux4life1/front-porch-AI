// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/services/chat/continue_glue.dart';

final _dialogue = RegExp(
  r'''"[^"\n]*(?:"|$)|“[^”\n]*(?:”|$)|‘[^’\n]*(?:’|$)|(?<!\w)'(?:[^'\n]|'(?=\w))*'(?!\w)''',
);
final _sentenceEnd = RegExp(r'[.!?]+(?=\s|$)|\n|$');
final _trailingModifier = RegExp(
  r',\s+[a-z]+ing\b|\s+(?:as|while)\s+you\b',
  caseSensitive: false,
);
final _lastUnfinishedClause = RegExp(r'(?:^|[.!?]\s+|\n)([^.!?\n]+)$');
final _closedSentence = RegExp(r'''(?<!\.)[.!?]["'”’)\]*_]*$''');
final _danglingSubject = RegExp(
  r"^(?:I|you|he|she|it|we|they|a|an|the)(?:['’](?:m|re|s|ve|d|ll))?$",
  caseSensitive: false,
);
final _danglingAuxiliary = RegExp(
  r"\b(?:is|are|was|were|am|will|would|should|can|could|may|might|must|"
  r"has|have|had|do|does|did|(?:is|are|was|were|wo|would|should|ca|could|"
  r"has|have|had|do|does|did)n['’]t)(?:\s+not)?$",
  caseSensitive: false,
);
final _newSubject = RegExp(r'^(?:I|You|He|She|It|We|They|A|An|The)\b');
final _leadingContinuationMark = RegExp(r'^\s*(?:\.{3,}|…+)\s*');
final _echoBoundary = RegExp(r'^[\s,.!?:;—…-]|^$');
final _playerReference = RegExp(
  r'\b(?:you|your|yours|yourself|the player)\b',
  caseSensitive: false,
);
final _playerTurnStart = RegExp(r"^[\s*_]*(?:I(?:['’](?:m|d|ll|ve))?|[mM]y)\s");
final _questionStart = RegExp(
  r'^[\s*_(\[]*(?:what|which|who|when|where|why|how|'
  r'do|does|did|can|could|will|would|should|is|are|was|were)\b',
  caseSensitive: false,
);

String? lastUnfinishedScenarioClause(String text) =>
    _lastUnfinishedClause.firstMatch(text.trimRight())?.group(1)?.trim();

bool restartsAfterDanglingClause(String prefix, String addition) {
  final clause = lastUnfinishedScenarioClause(prefix);
  return clause != null &&
      (_danglingSubject.hasMatch(clause) ||
          _danglingAuxiliary.hasMatch(clause)) &&
      _newSubject.hasMatch(addition.trimLeft());
}

String stripContinuationMark(String prefix, String addition) =>
    lastUnfinishedScenarioClause(prefix) == null
    ? addition
    : addition.replaceFirst(_leadingContinuationMark, '');

/// A chat model may restart the unfinished sentence before extending it.
/// Drop an exact echo so the remaining text joins at the existing boundary.
String stripScenarioContinueEcho(String visiblePrefix, String addition) {
  final clause = lastUnfinishedScenarioClause(visiblePrefix);
  final text = addition.trimLeft();
  if (clause == null || !clause.contains(' ') || !text.startsWith(clause)) {
    return addition;
  }
  final remainder = text.substring(clause.length);
  return _echoBoundary.hasMatch(remainder) ? remainder : addition;
}

/// Keep the narrator's text up to the first beat that takes the player's turn.
/// Check across the join when the previous reply ended mid-sentence.
/// Dialogue and open questions can address the player without advancing
/// their turn. This is a surface check, not a semantic attribution model.
String preserveScenarioContinueAgency(
  String visiblePrefix,
  String addition, {
  required String playerName,
}) {
  final appended = addition.trim();
  if (appended.isEmpty) return addition;
  // A closing quotation can end the saved sentence even though the quote
  // and its punctuation are masked during the agency check.
  final text = _closedSentence.hasMatch(visiblePrefix.trimRight())
      ? appended
      : glueContinueText(visiblePrefix, appended);
  final additionStart = text.length - appended.length;
  final narration = text.replaceAllMapped(
    _dialogue,
    (match) => ' ' * (match.end - match.start),
  );
  final name = RegExp.escape(playerName.trim());
  final playerLabel = name.isEmpty
      ? null
      : RegExp(r'^\s*' + name + r'\s*:', caseSensitive: false);
  final namedSubject = name.isEmpty
      ? null
      : RegExp(r'^[\s*_]*' + name + r"(?:['’]s)?\s");

  bool takesPlayerTurn(String sentence) {
    final openQuestion =
        sentence.trimRight().endsWith('?') && _questionStart.hasMatch(sentence);
    return (playerLabel?.hasMatch(sentence) ?? false) ||
        (!openQuestion &&
            (_playerTurnStart.hasMatch(sentence) ||
                (namedSubject?.hasMatch(sentence) ?? false) ||
                _playerReference.hasMatch(sentence)));
  }

  var start = 0;
  for (final end in _sentenceEnd.allMatches(narration)) {
    if (end.end > additionStart) {
      final sentence = narration.substring(start, end.end);
      if (takesPlayerTurn(sentence)) {
        // Keep a world beat before a trailing clause involving the player.
        for (final modifier in _trailingModifier.allMatches(sentence)) {
          final stop = start + modifier.start;
          if (stop > additionStart &&
              !takesPlayerTurn(sentence.substring(0, modifier.start))) {
            return '${text.substring(additionStart, stop).trimRight()}.';
          }
        }
        return text.substring(
          additionStart,
          start < additionStart ? additionStart : start,
        );
      }
    }
    start = end.end;
  }
  return addition;
}
