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

import 'package:front_porch_ai/services/chat/pockets.dart';

typedef ItemCardDraft = ({String item, String content});

List<ItemCardDraft> itemCardsFrom(List<PocketEvent> events) {
  if (events.isEmpty) return const [];
  final drafts = <ItemCardDraft>[];

  String placed(String where) => where.isEmpty ? '' : ' — $where';

  for (final e in events) {
    switch (e.kind) {
      case PocketOpKind.setdown:
        drafts.add((item: e.item, content: 'I set my ${e.item} down${placed(e.where)}.'));
      case PocketOpKind.give:
        drafts.add((
          item: e.item,
          content: e.to.isEmpty ? 'I handed my ${e.item} over.' : 'I gave my ${e.item} to ${e.to}.',
        ));
      case PocketOpKind.drop:
        drafts.add((item: e.item, content: 'I parted with my ${e.item}${placed(e.where)}.'));
      case PocketOpKind.wear:
      case PocketOpKind.remove:
      case PocketOpKind.pickup:
      case PocketOpKind.update:
      case PocketOpKind.transform:
        break; // handled below (outfit change) or deliberately silent
    }
  }

  final wears = [
    for (final e in events)
      if (e.kind == PocketOpKind.wear) e.item,
  ];
  final removes = [
    for (final e in events)
      if (e.kind == PocketOpKind.remove && e.clothing) e.item,
  ];
  if (wears.isNotEmpty && removes.isNotEmpty) {
    String short(List<String> names) => names.length <= 3 ? names.join(', ') : '${names.take(3).join(', ')}, …';
    drafts.add((item: wears.first, content: 'I changed into ${short(wears)} (out of ${short(removes)}).'));
  }

  return drafts;
}
