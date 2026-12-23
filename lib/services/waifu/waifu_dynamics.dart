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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/group_dynamics.dart';

/// Directed edges use the same append-only project slots as the transcript.
/// Only the relationship scale is shared with regular chat.
class WaifuDynamics {
  final _edges = <(int, int), ({int bond, bool rival})>{};

  void set(int from, int to, {required int bond, required bool rival}) {
    if (from == to) return;
    if (bond == 0 && !rival) {
      _edges.remove((from, to));
    } else {
      _edges[(from, to)] = (bond: bond.clamp(0, 120), rival: rival);
    }
  }

  bool competes(int from, int to) => _edges[(from, to)]?.rival ?? false;

  GroupDynamics read(List<CharacterCard> roster, int from) => GroupDynamics.of(
    focused: roster[from],
    roster: roster,
    idOf: (card) => roster.indexWhere((c) => identical(c, card)).toString(),
    relationships: {
      for (final entry in _edges.entries)
        if (entry.key.$1 == from) '${entry.key.$2}': entry.value.bond,
    },
  );

  List<Map<String, Object>> toJson() => [
    for (final entry in _edges.entries) {'from': entry.key.$1, 'to': entry.key.$2, 'bond': entry.value.bond, 'rival': entry.value.rival},
  ];

  void restore(Object? data, int count) {
    if (data is! List) return;
    for (final row in data) {
      if (row case {'from': final int from, 'to': final int to, 'bond': final int bond, 'rival': final bool rival}) {
        if (from >= 0 && from < count && to >= 0 && to < count) set(from, to, bond: bond, rival: rival);
      }
    }
  }
}
