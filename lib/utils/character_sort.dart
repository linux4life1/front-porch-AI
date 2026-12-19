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
import 'package:front_porch_ai/utils/character_id.dart';

enum CharacterSortMode {
  name('name'),
  recent('recent'),
  importDate('importDate'),
  messages('messages'),
  cardType('cardType');

  const CharacterSortMode(this.key);
  final String key;

  static CharacterSortMode fromKey(String key) => switch (key) {
    'cardType' => CharacterSortMode.cardType,
    'recent' => CharacterSortMode.recent,
    'importDate' => CharacterSortMode.importDate,
    'messages' => CharacterSortMode.messages,
    _ => CharacterSortMode.name,
  };
}

final DateTime _epochZero = DateTime.fromMillisecondsSinceEpoch(0);

List<CharacterCard> sortCharacters(
  List<CharacterCard> characters,
  CharacterSortMode mode, {
  Map<String, DateTime> lastActivity = const {},
  Map<String, int> messageCount = const {},
}) {
  final list = List<CharacterCard>.from(characters);

  int byName(CharacterCard a, CharacterCard b) => a.name.toLowerCase().compareTo(b.name.toLowerCase());

  int tie(int primary, CharacterCard a, CharacterCard b) => primary != 0 ? primary : byName(a, b);

  switch (mode) {
    case CharacterSortMode.cardType:
      list.sort((a, b) => tie(a.cardMode.index.compareTo(b.cardMode.index), a, b));
    case CharacterSortMode.name:
      list.sort(byName);
    case CharacterSortMode.recent:
      list.sort((a, b) {
        final at = lastActivity[a.stableGroupId] ?? _epochZero;
        final bt = lastActivity[b.stableGroupId] ?? _epochZero;
        return tie(bt.compareTo(at), a, b);
      });
    case CharacterSortMode.importDate:
      list.sort((a, b) => tie(dateAdded(b).compareTo(dateAdded(a)), a, b));
    case CharacterSortMode.messages:
      list.sort((a, b) {
        final ac = messageCount[a.stableGroupId] ?? 0;
        final bc = messageCount[b.stableGroupId] ?? 0;
        return tie(bc.compareTo(ac), a, b);
      });
  }
  return list;
}

List<T> sortFolders<T>(
  List<T> folders,
  CharacterSortMode mode, {
  required String Function(T folder) nameOf,
  required Iterable<CharacterCard> Function(T folder) cardsIn,
  Map<String, DateTime> lastActivity = const {},
  Map<String, int> messageCount = const {},
}) {
  int byName(T a, T b) => nameOf(a).toLowerCase().compareTo(nameOf(b).toLowerCase());
  final list = List<T>.from(folders);
  if (mode == CharacterSortMode.name || mode == CharacterSortMode.cardType) return list..sort(byName);

  int keyOf(CharacterCard c) => switch (mode) {
    CharacterSortMode.recent => (lastActivity[c.stableGroupId] ?? _epochZero).millisecondsSinceEpoch,
    CharacterSortMode.importDate => dateAdded(c).millisecondsSinceEpoch,
    _ => messageCount[c.stableGroupId] ?? 0,
  };
  final keys = <T, int?>{};
  for (final folder in list) {
    final cards = cardsIn(folder);
    keys[folder] = cards.isEmpty
        ? null
        : mode == CharacterSortMode.messages
        ? cards.fold<int>(0, (sum, c) => sum + keyOf(c))
        : cards.map(keyOf).reduce((a, b) => a > b ? a : b);
  }
  return list..sort((a, b) {
    final ka = keys[a];
    final kb = keys[b];
    if (ka == null || kb == null) {
      if (ka != kb) return ka == null ? 1 : -1;
      return byName(a, b);
    }
    final primary = kb.compareTo(ka);
    return primary != 0 ? primary : byName(a, b);
  });
}

List<GroupChat> sortGroups(List<GroupChat> groups) => List<GroupChat>.from(groups)..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

DateTime dateAdded(CharacterCard card) {
  final created = card.createdAt;
  if (created != null) return created;
  final epoch = _legacyFilenameEpoch(card);
  return epoch > 0 ? DateTime.fromMillisecondsSinceEpoch(epoch) : _epochZero;
}

int _legacyFilenameEpoch(CharacterCard card) {
  final imagePath = card.imagePath;
  if (imagePath == null) return 0;
  final basename = p.basenameWithoutExtension(imagePath);
  final lastUnderscore = basename.lastIndexOf('_');
  if (lastUnderscore == -1) return 0;
  return int.tryParse(basename.substring(lastUnderscore + 1)) ?? 0;
}
