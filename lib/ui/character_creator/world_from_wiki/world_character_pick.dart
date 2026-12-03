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

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/database/database.dart' show AppDatabase;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/story/story_chat_sources.dart';
import 'package:front_porch_ai/services/world_from_wiki/world_from_wiki.dart';
import 'package:front_porch_ai/utils/character_id.dart';

class WorldCharacterPick {
  WorldCharacterPick({Future<AppDatabase> Function()? database}) : _database = database ?? AppDatabase.instance;

  final Future<AppDatabase> Function() _database;

  List<CharacterCard> characters = const [];
  List<StoryChatSourceRow> rows = const [];
  bool loading = false;
  String query = '';

  CharacterCard? character;

  String sessionId = '';

  WorldBuildMode mode = WorldBuildMode.creative;
  bool copyCardLore = false;

  CharacterChatWorldSource? _source;
  String _sourceKey = '';

  bool get hasCharacter => character != null;
  bool get hasChat => sessionId.isNotEmpty;

  String? get pickError => character == null ? 'Pick a character first.' : null;

  StoryChatSourceRow? get pickedRow {
    for (final r in rows) {
      if (r.sessionId == sessionId) return r;
    }
    return null;
  }

  int get messageCount => pickedRow?.messageCount ?? 0;

  Future<void> load({required CharacterRepository repo, required StoryPipelineService? stories}) async {
    loading = true;
    try {
      await repo.whenLoaded;
      characters = [...repo.characters]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      rows = stories == null ? const [] : await stories.chatSources();
    } catch (e) {
      debugPrint('[World] character pick load miss: $e');
    } finally {
      loading = false;
    }
  }

  List<CharacterCard> get shownCharacters {
    final words = query.toLowerCase().split(RegExp(r'\s+'))..removeWhere((w) => w.isEmpty);
    if (words.isEmpty) return characters;
    return [
      for (final c in characters)
        if (words.every(c.name.toLowerCase().contains)) c,
    ];
  }

  List<StoryChatSourceRow> chatsOf(CharacterCard c) => worldChatRowsFor(rows, c.dbId ?? '');

  List<StoryChatSourceRow> get chats => character == null ? const [] : chatsOf(character!);

  void pick(CharacterCard c) {
    if (character?.dbId == c.dbId) return;
    character = c;
    sessionId = '';
    mode = WorldBuildMode.creative;
  }

  void pickSession(String id) {
    sessionId = id;
    mode = id.isEmpty ? WorldBuildMode.creative : WorldBuildMode.factsOnly;
  }

  String? warning(WorldWikiDepth depth) =>
      worldChatLengthWarning(messageCount, mode: mode, depth: worldCharacterDepth(depth));

  String get label {
    final c = character;
    if (c == null) return '';
    final row = pickedRow;
    return row == null ? "${c.name}'s card" : '${c.name} · ${row.sessionName}';
  }

  Future<CharacterChatWorldSource> buildSource() async {
    final c = character;
    if (c == null) throw StateError('no character picked');
    final key = '${c.dbId}/$sessionId';
    if (_source != null && _sourceKey == key) return _source!;
    final record = await loadWorldChatRecord(await _database(), card: c, sessionId: sessionId);
    _sourceKey = key;
    return _source = CharacterChatWorldSource(card: c, record: record);
  }

  Future<String> summary() async {
    if (sessionId.isEmpty) return '';
    final s = await buildSource();
    return s.record.summary;
  }

  World stamp(World world, {required bool active}) {
    final c = character;
    if (!active || c == null) return world;
    final stableId = stableGroupIdFrom(c.imagePath, c.name);
    world.sourceId = 'character:$stableId${sessionId.isEmpty ? '' : '/$sessionId'}';
    world.placeTraits['source'] = {
      'kind': 'character',
      'name': c.name,
      'characterId': stableId,
      if (sessionId.isNotEmpty) 'sessionId': sessionId,
      'mode': mode.name,
    };
    if (copyCardLore) {
      final have = {for (final e in world.lorebook.entries) e.name.trim().toLowerCase()};
      for (final e in c.lorebook?.entries ?? const <LorebookEntry>[]) {
        if (!e.enabled || !have.add(e.name.trim().toLowerCase())) continue;
        world.lorebook.entries.add(e);
      }
    }
    return world;
  }
}
