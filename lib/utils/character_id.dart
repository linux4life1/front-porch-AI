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

import 'package:path/path.dart' as p;
import 'package:front_porch_ai/models/models.dart';

String stableGroupIdFrom(String? imagePath, String name) {
  if (imagePath != null && imagePath.isNotEmpty) {
    return p.basenameWithoutExtension(imagePath);
  }

  return name.replaceAll(RegExp(r'[^\w\s]'), '').replaceAll(' ', '_');
}

String groupMemberStoreId(CharacterCard card) {
  final id = card.dbId;
  if (id != null && id.isNotEmpty) return id;
  return card.stableGroupId;
}

bool migrateGroupStoreKeys<T>(Map<String, T> store, Iterable<CharacterCard> members) {
  var changed = false;
  for (final member in members) {
    final dest = groupMemberStoreId(member);
    final legacy = member.stableGroupId;
    if (dest == legacy) continue;
    if (!store.containsKey(legacy)) continue;
    final moved = store.remove(legacy);
    if (!store.containsKey(dest) && moved is T) {
      store[dest] = moved;
    }
    changed = true;
  }
  return changed;
}

Map<String, String> groupMemberLegacyIdMap(Iterable<CharacterCard> members) {
  final map = <String, String>{};
  for (final member in members) {
    final dest = groupMemberStoreId(member);
    if (dest != member.stableGroupId) {
      map[member.stableGroupId] = dest;
    }
  }
  return map;
}

extension StableGroupId on CharacterCard {
  String get stableGroupId => stableGroupIdFrom(imagePath, name);
}
