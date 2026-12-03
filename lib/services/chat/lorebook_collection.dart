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
import 'package:front_porch_ai/services/world_chain.dart';

class LoreEntryRef {
  final LorebookEntry entry;
  final Lorebook book;

  final String sourceLabel;

  final String? chainId;

  final int? placeRank;

  const LoreEntryRef({
    required this.entry,
    required this.book,
    required this.sourceLabel,
    this.chainId,
    this.placeRank,
  });
}

List<LoreEntryRef> collectLoreEntryRefs({
  required List<CharacterCard> characters,
  Lorebook? chatLorebook,
  Lorebook? groupLorebook,

  List<String> chatWorldIds = const [],

  List<String> groupWorldNames = const [],

  required World? Function(String idOrName) resolveWorld,
  bool inherit = true,

  CharacterCard? speaker,

  List<World> settingChain = const [],
}) {
  final refs = <LoreEntryRef>[];
  final seenWorldIds = <String>{};

  final settingChainKey = settingChain.isEmpty ? null : settingChain.first.id;
  final rankOf = {for (var i = 0; i < settingChain.length; i++) settingChain[i].id: i};

  if (chatLorebook != null) {
    for (final e in chatLorebook.entries) {
      refs.add(LoreEntryRef(entry: e, book: chatLorebook, sourceLabel: 'chat'));
    }
  }

  if (groupLorebook != null) {
    for (final e in groupLorebook.entries) {
      refs.add(LoreEntryRef(entry: e, book: groupLorebook, sourceLabel: 'group'));
    }
  }

  void addWorld(String ref) {
    final world = resolveWorld(ref);
    if (world == null) return;
    for (final w in worldChain(world, resolveWorld)) {
      final key = w.id.isNotEmpty ? w.id : w.name;
      if (!seenWorldIds.add(key)) continue;
      final rank = rankOf[w.id];
      for (final e in w.lorebook.entries) {
        refs.add(
          LoreEntryRef(
            entry: e,
            book: w.lorebook,
            sourceLabel: 'world:${w.name}',
            chainId: rank == null ? null : settingChainKey,
            placeRank: rank,
          ),
        );
      }
    }
  }

  for (final ref in chatWorldIds) {
    addWorld(ref);
  }

  if (inherit) {
    for (final ch in _characterLoreSources(characters, speaker)) {
      final book = ch.lorebook;
      if (book != null) {
        for (final e in book.entries) {
          refs.add(LoreEntryRef(entry: e, book: book, sourceLabel: 'char:${ch.name}'));
        }
      }
      for (final worldName in ch.allWorldNames) {
        addWorld(worldName);
      }
    }
  }

  return refs;
}

List<CharacterCard> _characterLoreSources(List<CharacterCard> characters, CharacterCard? speaker) {
  if (speaker == null) return characters;
  for (final ch in characters) {
    if (identical(ch, speaker)) return [ch];
  }
  final id = speaker.dbId;
  if (id != null && id.isNotEmpty) {
    for (final ch in characters) {
      if (ch.dbId == id) return [ch];
    }
  }
  final name = speaker.name;
  if (name.isNotEmpty) {
    for (final ch in characters) {
      if (ch.name == name) return [ch];
    }
  }
  return const [];
}
