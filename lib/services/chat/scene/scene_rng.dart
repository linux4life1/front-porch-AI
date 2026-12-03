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

class Mulberry32 {
  Mulberry32(int seed) : _a = seed & _mask;

  static const int _mask = 0xFFFFFFFF;
  int _a;

  static int _imul(int a, int b) => (a * b) & _mask;

  double next() {
    _a = (_a + 0x6D2B79F5) & _mask;
    var t = _a;
    t = _imul(t ^ (t >> 15), t | 1);
    t = t ^ ((t + _imul(t ^ (t >> 7), t | 61)) & _mask);
    return (t ^ (t >> 14)) / 4294967296;
  }
}

int fnv1a32(String s) {
  var h = 2166136261;
  for (final rune in s.runes) {
    final unit = rune > 0xFFFF ? 0xD800 + ((rune - 0x10000) >> 10) : rune;
    h = ((h ^ unit) * 16777619) & 0xFFFFFFFF;
  }
  return h;
}

int sceneSeed({
  required String sessionSeed,
  required int dayCount,
  required String daypart,
  required String condition,
}) => fnv1a32('$sessionSeed|day-$dayCount|$daypart|$condition');
