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

class PocketItem {
  final String name;
  final String state;

  const PocketItem(this.name, {this.state = ''});

  factory PocketItem.clean(String name, {String state = ''}) =>
      PocketItem(tidyPocketText(name, kMaxItemNameChars), state: tidyPocketText(state, kMaxItemStateChars));

  bool get isEmpty => name.isEmpty;

  String get display => state.isEmpty ? name : '$name ($state)';

  PocketItem withState(String s) => PocketItem(name, state: tidyPocketText(s, kMaxItemStateChars));

  Map<String, dynamic> toJson() => {'name': name, if (state.isNotEmpty) 'state': state};

  factory PocketItem.parseDisplay(String raw) {
    final s = raw.trim();
    if (s.endsWith(')')) {
      final open = s.lastIndexOf('(');
      if (open > 0) {
        final name = s.substring(0, open).trim();
        final state = s.substring(open + 1, s.length - 1).trim();
        if (name.isNotEmpty && state.isNotEmpty) {
          return PocketItem.clean(name, state: state);
        }
      }
    }
    return PocketItem.clean(s);
  }

  static PocketItem? fromJson(Object? raw) {
    if (raw is String) {
      final i = PocketItem.clean(raw);
      return i.isEmpty ? null : i;
    }
    if (raw is! Map) return null;
    final i = PocketItem.clean((raw['name'] ?? '').toString(), state: (raw['state'] ?? '').toString());
    return i.isEmpty ? null : i;
  }

  @override
  bool operator ==(Object other) => other is PocketItem && other.name == name && other.state == state;

  @override
  int get hashCode => Object.hash(name, state);

  @override
  String toString() => display;
}

class SetAsideItem {
  final PocketItem item;
  final bool clothing;
  final int day;

  const SetAsideItem(this.item, {required this.clothing, this.day = 0});

  SetAsideItem withItem(PocketItem it) => SetAsideItem(it, clothing: clothing, day: day);

  Map<String, dynamic> toJson() => {...item.toJson(), 'clothing': clothing, if (day > 0) 'day': day};

  static SetAsideItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final i = PocketItem.fromJson(raw);
    if (i == null) return null;
    return SetAsideItem(i, clothing: raw['clothing'] == true, day: (raw['day'] as num?)?.toInt() ?? 0);
  }
}

enum PocketSection { worn, carrying, setAside }
