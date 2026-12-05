// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/services/chat/continue_glue.dart';

final _dialogue = RegExp(
  r'''"[^"\n]*(?:"|$)|“[^”\n]*(?:”|$)|‘[^’\n]*(?:’|$)|(?<!\w)'(?:[^'\n]|'(?=\w))*'(?!\w)''',
);
final _sentenceEnd = RegExp(r'[.!?]+(?=\s|$)|\n|$');
final _lastUnfinishedClause = RegExp(r'(?:^|[.!?]\s+|\n)([^.!?\n]+)$');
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

/// A chat model may restart the unfinished sentence before extending it.
/// Drop an exact echo so the remaining text joins at the existing boundary.
String stripScenarioContinueEcho(String visiblePrefix, String addition) {
  final clause = _lastUnfinishedClause
      .firstMatch(visiblePrefix.trimRight())
      ?.group(1)
      ?.trim();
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
  final text = glueContinueText(visiblePrefix, appended);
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

  var start = 0;
  for (final end in _sentenceEnd.allMatches(narration)) {
    if (end.end > additionStart) {
      final sentence = narration.substring(start, end.end);
      final openQuestion =
          sentence.trimRight().endsWith('?') &&
          _questionStart.hasMatch(sentence);
      if ((playerLabel?.hasMatch(sentence) ?? false) ||
          (!openQuestion &&
              (_playerTurnStart.hasMatch(sentence) ||
                  (namedSubject?.hasMatch(sentence) ?? false) ||
                  _playerReference.hasMatch(sentence)))) {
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
