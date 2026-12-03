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

import 'pockets_limits.dart';

enum PocketOpKind {
  wear,
  remove,
  pickup,
  drop,
  give,
  setdown,
  update,
  transform;

  static PocketOpKind? parse(String raw) {
    final s = raw.trim().toLowerCase();
    for (final v in PocketOpKind.values) {
      if (v.name == s) return v;
    }
    return const {
      'put_on': PocketOpKind.wear,
      'puton': PocketOpKind.wear,
      'equip': PocketOpKind.wear,
      'take_off': PocketOpKind.remove,
      'takeoff': PocketOpKind.remove,
      'unequip': PocketOpKind.remove,
      'take': PocketOpKind.pickup,
      'pick_up': PocketOpKind.pickup,
      'get': PocketOpKind.pickup,
      'discard': PocketOpKind.drop,
      'lose': PocketOpKind.drop,
      'hand': PocketOpKind.give,
      'set_down': PocketOpKind.setdown,
      'put_down': PocketOpKind.setdown,
      'putdown': PocketOpKind.setdown,
      'set_aside': PocketOpKind.setdown,
      'setaside': PocketOpKind.setdown,
      'place': PocketOpKind.setdown,
      'stow': PocketOpKind.setdown,
      'become': PocketOpKind.transform,
      'becomes': PocketOpKind.transform,
    }[s];
  }
}

class PocketOpReport {
  final PocketOpKind kind;
  final String item;
  final String to;
  final String state;
  final String where;

  const PocketOpReport({required this.kind, required this.item, this.to = '', this.state = '', this.where = ''});

  static PocketOpReport? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final kind = PocketOpKind.parse((raw['op'] ?? '').toString());
    if (kind == null) return null;
    final item = tidyPocketText((raw['item'] ?? '').toString(), kMaxItemNameChars);
    if (item.isEmpty) return null;
    return PocketOpReport(
      kind: kind,
      item: item,
      to: tidyPocketText((raw['to'] ?? '').toString(), kMaxItemNameChars),
      state: tidyPocketText((raw['state'] ?? '').toString(), kMaxItemStateChars),
      where: tidyPocketText((raw['where'] ?? '').toString(), kMaxItemStateChars),
    );
  }
}

class PocketEvent {
  final PocketOpKind kind;
  final String item;
  final String to;
  final String where;

  final bool clothing;

  final bool bulk;

  const PocketEvent({
    required this.kind,
    required this.item,
    this.to = '',
    this.where = '',
    this.clothing = false,
    this.bulk = false,
  });
}
