// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Front Porch AI is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

// Wait for whitespace after punctuation. A token can end midway through
// a decimal, a quoted cue or an ellipsis.
// TurnProgress.finishReplyStream and the stop path flush the final tail.
final RegExp _sentenceEndRe = RegExp(r'[.!?]\s|\n');
final RegExp _clauseEndRe = RegExp(r',\s|;\s|\s[—–-]\s');

String drainCompleteSentences(String buffer, void Function(String) emit) {
  bool emitted = true;
  while (emitted) {
    emitted = false;

    if (_sentenceEndRe.hasMatch(buffer)) {
      final match = _sentenceEndRe.firstMatch(buffer)!;
      final raw = buffer.substring(0, match.end);
      final sentence = raw.trim();
      buffer = buffer.substring(match.end);
      // The previous token can already have emitted a clause or period.
      // A standalone newline still starts a new line for voice directions.
      emit(raw.endsWith('\n') ? '$sentence\n' : sentence);
      emitted = true;
      continue;
    }

    if (buffer.length > 80) {
      if (_clauseEndRe.hasMatch(buffer)) {
        Match? lastMatch;
        for (final m in _clauseEndRe.allMatches(buffer)) {
          if (m.start > 30) lastMatch = m; // at least 30 chars per chunk
        }
        if (lastMatch != null) {
          final chunk = buffer.substring(0, lastMatch.end).trim();
          buffer = buffer.substring(lastMatch.end);
          if (chunk.isNotEmpty) {
            emit(chunk);
            emitted = true;
          }
        }
      }
    }
  }
  return buffer;
}
