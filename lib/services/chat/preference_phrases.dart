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

const kMaxPreferencePhrases = 5;

const kMaxPreferencePhraseChars = 80;

const kMaxPreferenceListChars = 400;

List<String> sanitizePreferencePhrases(
  List<String> raw, {
  int maxPhrases = kMaxPreferencePhrases,
  int maxPhraseChars = kMaxPreferencePhraseChars,
  int maxTotalChars = kMaxPreferenceListChars,
}) {
  final out = <String>[];
  final seen = <String>{};
  var budget = maxTotalChars;

  for (final entry in raw) {
    if (out.length >= maxPhrases) break;
    var s = entry.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s.isEmpty) continue;
    if (s.length > maxPhraseChars) {
      s = '${s.substring(0, maxPhraseChars).trimRight()}…';
    }
    final key = s.toLowerCase();
    if (!seen.add(key)) continue;
    if (s.length > budget) break;
    budget -= s.length;
    out.add(s);
  }
  return out;
}
