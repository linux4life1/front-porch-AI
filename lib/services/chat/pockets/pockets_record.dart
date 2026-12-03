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

import 'pockets_items.dart';
import 'pockets_limits.dart';
import 'pockets_names.dart';

class Pockets {
  final List<PocketItem> worn;
  final List<PocketItem> carrying;

  final List<SetAsideItem> setAside;

  Pockets({List<PocketItem>? worn, List<PocketItem>? carrying, List<SetAsideItem>? setAside})
    : worn = worn ?? [],
      carrying = carrying ?? [],
      setAside = setAside ?? [];

  bool get isEmpty => worn.isEmpty && carrying.isEmpty && setAside.isEmpty;

  Pockets copy() => Pockets(worn: [...worn], carrying: [...carrying], setAside: [...setAside]);

  List<SetAsideItem> setAsideOn(int day) => [
    for (final e in setAside)
      if (!e.clothing || e.day <= 0 || e.day >= day) e,
  ];

  void expireSetAside(int day) => setAside.removeWhere((e) => e.clothing && e.day > 0 && e.day < day);

  Map<String, dynamic> toJson() => {
    'worn': [for (final i in worn) i.toJson()],
    'carrying': [for (final i in carrying) i.toJson()],
    if (setAside.isNotEmpty) 'set_aside': [for (final e in setAside) e.toJson()],
  };

  Map<String, dynamic> toJsonOn(int day) => {
    'worn': [for (final i in worn) i.toJson()],
    'carrying': [for (final i in carrying) i.toJson()],
    if (setAsideOn(day).isNotEmpty) 'set_aside': [for (final e in setAsideOn(day)) e.toJson()],
  };

  static Pockets fromJson(Object? raw) {
    if (raw is! Map) return Pockets();
    List<PocketItem> list(Object? v, int max) => [
      for (final e in (v is List ? v : const []).take(max)) ?PocketItem.fromJson(e),
    ];
    return Pockets(
      worn: list(raw['worn'], kMaxWorn),
      carrying: list(raw['carrying'], kMaxCarrying),
      setAside: [
        for (final e in (raw['set_aside'] is List ? raw['set_aside'] as List : const []).take(kMaxSetAside))
          ?SetAsideItem.fromJson(e),
      ],
    );
  }

  List<String> get wornDisplay => [for (final i in worn) i.display];
  List<String> get carryingDisplay => [for (final i in carrying) i.display];

  static Map<String, dynamic> cardJsonFrom({required List<String> worn, required List<String> carrying}) {
    final wornItems = [
      for (final s in worn) PocketItem.parseDisplay(s),
    ].where((i) => !i.isEmpty && !isEmptyWardrobeRef(i.name));
    final p = Pockets.fromJson({
      'worn': [for (final i in wornItems) i.toJson()],
      'carrying': [for (final s in carrying) PocketItem.parseDisplay(s).toJson()],
    });
    return p.isEmpty ? const {} : p.toJson();
  }
}
