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

Map<String, dynamic> memberSeedOverrides(Object? members, String? libId) {
  final m = members is Map ? members[libId] : null;
  if (m is! Map) return const {};
  final out = <String, dynamic>{};
  void ranged(String key, int lo, int hi) {
    if (m[key] case final num v when v.isFinite) {
      out[key] = v.toInt().clamp(lo, hi);
    }
  }

  void flag(String key) {
    if (m[key] case final bool v) out[key] = v;
  }

  ranged('affection', -300, 300);
  ranged('longTermScore', -300, 300);
  final posted = m['trust'];
  if (!out.containsKey('longTermScore') && posted is num && posted.isFinite && posted.abs() > 100) {
    out['longTermScore'] = posted.toInt().clamp(-300, 300);
  } else {
    ranged('trust', -100, 100);
  }
  if (m['emotion'] case final String e when e.trim().isNotEmpty) {
    out['emotion'] = e.trim();
  }
  if (m['emotionIntensity'] case final String i when _intensities.contains(i)) {
    out['emotionIntensity'] = i;
  }
  flag('verificationEnabled');
  ranged('verificationMaxReprocesses', 1, 5);
  ranged('verificationStrictness', 1, 5);
  if (m['needsPace'] case final String p when _paces.contains(p)) {
    out['needsPace'] = p;
  }
  if (m['needsOff'] case final List off) {
    out['needsOff'] = <String>[
      for (final n in off)
        if (n is String && _needs.contains(n)) n,
    ];
  }
  for (final need in _needs) {
    ranged('needsBaseline${need[0].toUpperCase()}${need.substring(1)}', 0, 100);
  }
  flag('enjoysLowHygiene');
  return out;
}

const _intensities = ['mild', 'moderate', 'strong'];

const _paces = ['sloth', 'normal', 'fast'];

const _needs = ['hunger', 'bladder', 'energy', 'social', 'fun', 'hygiene', 'comfort'];
