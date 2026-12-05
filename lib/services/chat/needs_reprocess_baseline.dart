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

Map<String, int> needsPreImpactBaseline(Map<String, dynamic> meta, Map preState) {
  final stashed = _needsVectorFrom(meta['needs_pre_impact']);
  if (stashed.isNotEmpty) return stashed;
  final preTurn = _needsVectorFrom(meta['needs_pre_turn_vector']);
  if (preTurn.isNotEmpty) return preTurn;
  return _needsVectorFrom((preState['needs'] as Map?)?['vector']);
}

Map<String, int> _needsVectorFrom(Object? raw) {
  if (raw is! Map) return <String, int>{};
  return {
    for (final e in raw.entries)
      if (e.value is num) e.key.toString(): (e.value as num).toInt(),
  };
}
