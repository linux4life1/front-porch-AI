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

part of 'data_migration_service.dart';

extension _DataMigrationImports on DataMigrationService {
  Future<void> _migrateCharacters() async {
    final prefs = await SharedPreferences.getInstance();
    final rootPath = prefs.getString('root_path');
    final directory = await getApplicationDocumentsDirectory();
    final basePath = rootPath ?? directory.path;
    final charDir = Directory('$basePath/KoboldManager/Characters');
    if (!await charDir.exists()) return;

    final v2Service = V2CardService();

    await for (final entity in charDir.list()) {
      if (entity is! File || !entity.path.toLowerCase().endsWith('.png')) {
        continue;
      }

      try {
        final card = await v2Service.readCard(entity.path);
        if (card == null) continue;

        final basename = card.imagePath != null
            ? card.imagePath!.split(RegExp(r'[/\\]')).last
            : entity.path.split(RegExp(r'[/\\]')).last;
        if (await _db.getCharacterByImagePath(basename) != null) {
          debugPrint('DB_MIGRATION: Skipping already-imported: ${card.name}');
          continue;
        }

        await _db.insertCharacter(
          CharactersCompanion(
            name: Value(card.name),
            description: Value(card.description),
            personality: Value(card.personality),
            scenario: Value(card.scenario),
            firstMessage: Value(card.firstMessage),
            mesExample: Value(card.mesExample),
            systemPrompt: Value(card.systemPrompt),
            postHistoryInstructions: Value(card.postHistoryInstructions),
            alternateGreetings: Value(jsonEncode(card.alternateGreetings)),
            tags: Value(jsonEncode(card.tags)),
            imagePath: Value(card.imagePath != null ? card.imagePath!.split(RegExp(r'[/\\]')).last : null),
            ttsVoice: Value(card.ttsVoice),
            lorebook: Value(card.lorebook != null ? jsonEncode(card.lorebook!.toJson()) : null),
            worldNames: Value(jsonEncode(card.worldNames)),
            loreWorldNames: Value(card.loreWorldNames == null ? null : jsonEncode(card.loreWorldNames)),
          ),
        );
        debugPrint('DB_MIGRATION: Imported character: ${card.name}');
      } catch (e) {
        debugPrint('DB_MIGRATION: Failed to import character ${entity.path}: $e');
      }
    }
  }

  Future<void> _migrateChatSessions() async {
    final prefs = await SharedPreferences.getInstance();
    final rootPath = prefs.getString('root_path');
    final docsDir = await getApplicationDocumentsDirectory();
    final chatsPath = rootPath != null ? '$rootPath/chats' : '${docsDir.path}/chats';

    final chatsDir = Directory(chatsPath);
    if (!await chatsDir.exists()) return;

    await for (final charDir in chatsDir.list()) {
      if (charDir is! Directory) continue;

      final charId = charDir.path.split(Platform.pathSeparator).last;

      if (charId == 'groups') continue;

      final character = await _db.getCharacterByImagePath(charId);

      String? dbCharacterId;
      if (character != null) {
        dbCharacterId = character.id;
      } else {
        final allChars = await _db.getAllCharacters();
        for (final c in allChars) {
          if (c.imagePath != null) {
            final basename = c.imagePath!.split(Platform.pathSeparator).last;
            final nameNoExt = basename.replaceAll('.png', '').replaceAll('.PNG', '');
            if (nameNoExt == charId) {
              dbCharacterId = c.id;
              break;
            }
          }
        }
      }

      String? groupId;
      if (charId.startsWith('group_')) {
        groupId = charId.replaceFirst('group_', '');
      }

      await for (final entity in charDir.list()) {
        if (entity is! File || !entity.path.endsWith('.json')) continue;

        try {
          final sessionId = entity.path.split(Platform.pathSeparator).last.replaceAll('.json', '');

          final content = await entity.readAsString();
          final decoded = jsonDecode(content);

          List<dynamic> msgList;
          String authorNote = '';
          int authorNoteDepth = 4;
          String? sessionName;
          String? sessionDescription;
          String? parentSession;
          int? forkIndex;

          if (decoded is List) {
            msgList = decoded;
          } else if (decoded is Map) {
            final rawMessages = decoded['messages'];
            if (rawMessages is! List) {
              _unimportedFiles.add(entity.path);
              debugPrint(
                'DB_MIGRATION: Session ${entity.path} has no "messages" list '
                '— keeping the file instead of importing it empty',
              );
              continue;
            }
            msgList = rawMessages;
            authorNote = decoded['author_note'] ?? '';
            authorNoteDepth = decoded['author_note_depth'] ?? 4;
            sessionName = decoded['session_name'];
            sessionDescription = decoded['session_description'];
            parentSession = decoded['parent_session'];
            forkIndex = decoded['fork_index'];
          } else {
            continue;
          }

          final timestamp = int.tryParse(sessionId) ?? 0;
          final createdAt = DateTime.fromMillisecondsSinceEpoch(timestamp);

          await _db.insertSession(
            SessionsCompanion.insert(
              id: sessionId,
              characterId: Value(dbCharacterId),
              groupId: Value(groupId),
              name: Value(sessionName),
              description: Value(sessionDescription),
              authorNote: Value(authorNote),
              authorNoteDepth: Value(authorNoteDepth),
              parentSession: Value(parentSession),
              forkIndex: Value(forkIndex),
              createdAt: Value(createdAt),
              updatedAt: Value(createdAt),
            ),
          );

          final messageBatch = <MessagesCompanion>[];
          for (int i = 0; i < msgList.length; i++) {
            final m = msgList[i];
            final swipes = m['swipes'] as List<dynamic>?;
            final swipeDurations = m['swipe_durations'] as List<dynamic>?;

            messageBatch.add(
              MessagesCompanion(
                sessionId: Value(sessionId),
                position: Value(i),
                sender: Value(m['sender'] ?? ''),
                isUser: Value(m['is_user'] ?? false),
                characterId: Value(m['character_id']),
                swipes: Value(jsonEncode(swipes ?? [m['text'] ?? ''])),
                swipeIndex: Value(m['swipe_index'] ?? 0),
                swipeDurations: Value(jsonEncode(swipeDurations ?? [0])),
              ),
            );
          }
          if (messageBatch.isNotEmpty) {
            await _db.insertMessages(messageBatch);
          }

          debugPrint('DB_MIGRATION: Imported session $sessionId with ${msgList.length} messages');
        } catch (e) {
          _unimportedFiles.add(entity.path);
          debugPrint('DB_MIGRATION: Failed to import session ${entity.path}: $e');
        }
      }
    }
  }

  Future<void> _migrateGroupChats() async {
    final prefs = await SharedPreferences.getInstance();
    final rootPath = prefs.getString('root_path');
    final docsDir = await getApplicationDocumentsDirectory();
    final groupsPath = rootPath != null ? '$rootPath/chats/groups' : '${docsDir.path}/chats/groups';

    final groupsDir = Directory(groupsPath);
    if (!await groupsDir.exists()) return;

    await for (final entity in groupsDir.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;

      try {
        final json = jsonDecode(await entity.readAsString());
        await _db.insertGroup(
          GroupsCompanion.insert(
            id: json['id'] ?? '',
            name: json['name'] ?? 'Group Chat',
            characterIds: const Value('[]'),
            turnOrder: Value(json['turn_order'] ?? 'roundRobin'),
            autoAdvance: Value(json['auto_advance'] ?? false),
            directorMode: Value(json['director_mode'] ?? false),
            firstMessage: Value(json['first_message'] ?? ''),
            scenario: Value(json['scenario'] ?? ''),
            systemPrompt: Value(json['system_prompt'] ?? ''),
            inheritCharacterLorebooks: Value(json['inherit_character_lorebooks'] as bool? ?? true),
          ),
        );
        debugPrint('DB_MIGRATION: Imported group: ${json['name']}');
      } catch (e) {
        _unimportedFiles.add(entity.path);
        debugPrint('DB_MIGRATION: Failed to import group ${entity.path}: $e');
      }
    }
  }

  Future<void> _migrateWorlds() async {
    final prefs = await SharedPreferences.getInstance();
    final rootPath = prefs.getString('root_path');
    final docsDir = await getApplicationDocumentsDirectory();
    final worldsPath = rootPath != null ? '$rootPath/worlds' : '${docsDir.path}/worlds';

    final worldsDir = Directory(worldsPath);
    if (!await worldsDir.exists()) return;

    await for (final entity in worldsDir.list()) {
      if (entity is! File || !entity.path.toLowerCase().endsWith('.json')) {
        continue;
      }

      try {
        final json = jsonDecode(await entity.readAsString());
        final rawClimate = json['climateEnabled'] ?? json['climate_enabled'];
        await _db.insertWorld(
          WorldsCompanion(
            name: Value(json['name'] ?? 'New World'),
            description: Value(json['description'] ?? ''),
            lorebook: Value(json['lorebook'] != null ? jsonEncode(json['lorebook']) : null),
            linkedCharacterName: Value(json['linked_character_name']),
            climateEnabled: rawClimate is bool ? Value(rawClimate) : const Value.absent(),
          ),
        );
        debugPrint('DB_MIGRATION: Imported world: ${json['name']}');
      } catch (e) {
        _unimportedFiles.add(entity.path);
        debugPrint('DB_MIGRATION: Failed to import world ${entity.path}: $e');
      }
    }
  }

  Future<void> _migrateFolders() async {
    final prefs = await SharedPreferences.getInstance();
    final rootPath = prefs.getString('root_path');
    final directory = await getApplicationDocumentsDirectory();
    final basePath = rootPath ?? directory.path;
    final foldersFile = File('$basePath/KoboldManager/character_folders.json');
    if (!await foldersFile.exists()) return;

    try {
      final json = jsonDecode(await foldersFile.readAsString());
      final foldersList = json['folders'] as List? ?? [];

      final idMap = <String, String>{};

      for (final f in foldersList) {
        if (f['parentId'] != null) continue;
        final newId = await _db.insertFolder(FoldersCompanion(name: Value(f['name'] ?? '')));
        idMap[f['id']] = newId;
      }

      for (final f in foldersList) {
        if (f['parentId'] == null) continue;
        final parentId = idMap[f['parentId']];
        final newId = await _db.insertFolder(FoldersCompanion(name: Value(f['name'] ?? ''), parentId: Value(parentId)));
        idMap[f['id']] = newId;
      }

      for (final f in foldersList) {
        final folderId = idMap[f['id']];
        if (folderId == null) continue;

        final charPaths = List<String>.from(f['characterPaths'] ?? []);
        for (final charPath in charPaths) {
          final allChars = await _db.getAllCharacters();
          for (final c in allChars) {
            if (c.imagePath != null && c.imagePath!.endsWith(charPath)) {
              await _db.updateCharacter(
                CharactersCompanion(
                  id: Value(c.id),
                  name: Value(c.name),
                  folderId: Value(folderId),
                  updatedAt: Value(DateTime.now()),
                ),
              );
              break;
            }
          }
        }
      }

      debugPrint('DB_MIGRATION: Imported ${foldersList.length} folders');
    } catch (e) {
      _unimportedFiles.add(foldersFile.path);
      debugPrint('DB_MIGRATION: Failed to import folders: $e');
    }
  }

  Future<void> _migratePersonas() async {
    final prefs = await SharedPreferences.getInstance();
    final activeId = prefs.getString('active_persona_id') ?? '';
    final jsonList = prefs.getStringList('user_personas');

    if (jsonList == null || jsonList.isEmpty) {
      await _migrateLegacyPersonaFields(prefs);
      return;
    }

    for (final str in jsonList) {
      try {
        final json = jsonDecode(str);
        final id = json['id'] ?? DateTime.now().millisecondsSinceEpoch.toString();
        await _db.insertPersona(
          PersonasCompanion.insert(
            id: id,
            title: Value(json['title'] ?? ''),
            name: Value(json['name'] ?? 'User'),
            persona: Value(json['persona'] ?? ''),
            avatarPath: Value(json['avatar_path']),
            isActive: Value(id == activeId),
          ),
        );
        debugPrint('DB_MIGRATION: Imported persona: ${json['name']}');
      } catch (e) {
        debugPrint('DB_MIGRATION: Failed to import persona: $e');
      }
    }
  }

  Future<void> _migrateLegacyPersonaFields(SharedPreferences prefs) async {
    final name = prefs.getString('user_name') ?? '';
    final description = prefs.getString('user_persona') ?? '';
    if (name.trim().isEmpty && description.trim().isEmpty) return;
    final carriedName = name.trim().isEmpty ? 'User' : name;

    final live = await _db.getAllPersonas();
    if (live.isEmpty) {
      await _db.insertPersona(
        PersonasCompanion.insert(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          name: Value(carriedName),
          persona: Value(description),
          isActive: const Value(true),
        ),
      );
      return;
    }

    final seed = live.length == 1 ? live.single : null;
    final untouched =
        seed != null &&
        seed.name == 'User' &&
        seed.title.isEmpty &&
        seed.persona.isEmpty &&
        seed.avatarPath == null &&
        seed.birthday == null;
    if (!untouched) {
      debugPrint(
        'DB_MIGRATION: Old persona name not carried: the library already '
        'has its own persona',
      );
      return;
    }
    await _db.updatePersona(seed.toCompanion(false).copyWith(name: Value(carriedName), persona: Value(description)));
  }
}
