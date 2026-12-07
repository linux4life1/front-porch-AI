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

library;

const Set<String> kObjectiveMentionStopwords = {
  'about',
  'after',
  'again',
  'their',
  'there',
  'these',
  'those',
  'thing',
  'things',
  'something',
  'someone',
  'somewhere',
  'being',
  'doing',
  'going',
  'gets',
  'goes',
  'have',
  'having',
  'into',
  'just',
  'like',
  'make',
  'makes',
  'making',
  'more',
  'most',
  'much',
  'must',
  'need',
  'needs',
  'other',
  'over',
  'some',
  'take',
  'takes',
  'taking',
  'than',
  'that',
  'them',
  'then',
  'they',
  'this',
  'time',
  'truly',
  'very',
  'want',
  'wants',
  'what',
  'when',
  'where',
  'which',
  'while',
  'will',
  'with',
  'without',
  'would',
  'your',
  'yours',
  'from',
  'find',
  'finds',
  'finally',
  'genuinely',
  'herself',
  'himself',
  'themselves',
  'toward',
  'towards',
};

bool objectivesMentionedIn(String recentLowerText, Iterable<String> questTexts, {Set<String> ignore = const {}}) {
  if (recentLowerText.trim().isEmpty) return false;
  for (final text in questTexts) {
    for (final w in objectiveContentWords(text, ignore: ignore)) {
      if (RegExp('\\b${RegExp.escape(w)}').hasMatch(recentLowerText)) {
        return true;
      }
    }
  }
  return false;
}

List<String> objectiveContentWords(String text, {Set<String> ignore = const {}}) => [
  for (final m in RegExp(r"[a-z][a-z']{3,}").allMatches(text.toLowerCase()))
    if (!kObjectiveMentionStopwords.contains(m.group(0)!) && !ignore.contains(m.group(0)!)) m.group(0)!,
];
