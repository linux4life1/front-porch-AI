// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/services/memory_service.dart';

import 'rag_cover_receipt.dart';

/// Only explicit, sufficiently specific questions can trigger a search on
/// their own. Do not draw terms from the speaker label, moods or Journal.
final _question = RegExp(
  r'\b(?:what|where|when|which|who|whose|how many|how much)\b[^?!.]*\?',
  caseSensitive: false,
);

const _filler = {
  'where',
  'how',
  'many',
  'whose',
  'can',
  'will',
  'put',
  'get',
  'give',
  'gave',
  'say',
  'said',
  'tell',
  'told',
  'own',
  'now',
  'end',
  'last',
  'latest',
  'current',
  'remember',
  'recall',
  'please',
  'again',
};

// Journal cover ignores short tokens. Even a single digit can distinguish
// two otherwise identical references (for example, locker 4 and locker 7).
final _number = RegExp(r'\b\d+\b');
const _directions = {'north', 'south', 'east', 'west'};

Set<String> _terms(String text) => {
  ...coverContentTokens(text).difference(_filler),
  for (final n in _number.allMatches(text)) n[0]!,
};

List<Set<String>> recallQuestions(String text) =>
    [for (final match in _question.allMatches(text)) _terms(match[0]!)]
        .where((terms) => terms.length >= 2)
        .take(2)
        .toList();

final _sender = RegExp(r'^[^:\n]{1,40}:\s*');

/// Score only authorized, uncovered text. Keep vector order on ties except
/// when a later observation in the same chat matches the same subject.
List<RetrievedMemory> questionEvidence(
  List<RetrievedMemory> windows,
  Iterable<Set<String>> questions,
) {
  if (windows.isEmpty) return const [];
  // A Data Bank hit is a document, not a turn in a transcript.
  if (windows.first.sessionId == 'databank') return [windows.first];
  final chosen = <RetrievedMemory>[];
  for (final terms in questions) {
    final qualifiers = terms
        .where((t) => _directions.contains(t) || _number.hasMatch(t))
        .toSet();
    RetrievedMemory? best;
    var matched = <String>{};
    for (final window in windows) {
      if (window.sessionId == 'databank') continue;
      final lines = window.content.split('\n');
      final aligned =
          lines.length == window.positionEnd - window.positionStart + 1;
      // A continuation line inherits the preceding label, but its source
      // stays the full range unless line and message counts agree.
      var speaker = '';
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i].trim();
        final prefix = _sender.firstMatch(line);
        if (prefix != null) speaker = prefix[0]!.trim();
        final body = line.substring(prefix?.end ?? 0);
        if (body.endsWith('?')) continue;
        final overlap = terms.intersection(_terms(body));
        // A shared noun alone (or only half a compound subject) is weak
        // evidence. Never substitute the longest line on a miss.
        if (overlap.length * 3 < terms.length * 2 ||
            !overlap.containsAll(qualifiers)) {
          continue;
        }
        final pos = aligned ? window.positionStart + i : window.positionStart;
        if (best != null &&
            overlap.length <= matched.length &&
            !(overlap.containsAll(matched) &&
                window.sessionId == best.sessionId &&
                pos > best.positionEnd)) {
          continue;
        }
        matched = overlap;
        best = RetrievedMemory(
          content: prefix == null && !aligned && speaker.isNotEmpty
              ? '$speaker $line'
              : line,
          characterId: window.characterId,
          sessionId: window.sessionId,
          positionStart: pos,
          positionEnd: aligned ? pos : window.positionEnd,
          score: window.score,
        );
      }
    }
    final winner = best;
    if (winner != null && !chosen.any((m) => m.content == winner.content)) {
      chosen.add(winner);
    }
  }
  return chosen;
}
