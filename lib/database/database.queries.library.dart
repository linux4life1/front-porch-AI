// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Sync-meta, purge, character, and avatar queries.

part of 'database.dart';

extension AppDatabaseLibraryQueries on AppDatabase {
  Future<void> bumpSyncVersion() async {
    await customUpdate(
      'UPDATE sync_meta SET version = version + 1, '
      'last_modified_at = ? WHERE id = 1',
      variables: [Variable(DateTime.now().millisecondsSinceEpoch ~/ 1000)],
      updates: {syncMeta},
    );
  }

  Future<int> purgeDeletedRows({Set<String> skipTables = const {}}) async {
    int total = 0;
    for (final table in ['messages', 'sessions', 'characters', 'groups', 'folders', 'personas', 'worlds']) {
      if (skipTables.contains(table)) {
        debugPrint('[DB] Skipping purge of soft-deleted rows in $table (deletion signal protection for cloud sync)');
        continue;
      }
      final count = await customUpdate('DELETE FROM $table WHERE deleted_at IS NOT NULL', updates: {});
      if (count > 0) {
        debugPrint('[DB] Purged $count deleted rows from $table');
        total += count;
      }
    }
    if (total > 0) {
      debugPrint('[DB] Purged $total deleted rows total — running VACUUM');
      await customStatement('VACUUM');
      debugPrint('[DB] VACUUM complete');
    }
    return total;
  }

  Future<List<Character>> getAllCharacters() => (select(characters)..where((c) => c.deletedAt.isNull())).get();

  Future<Character> getCharacterById(String id) => (select(characters)..where((c) => c.id.equals(id))).getSingle();

  Future<Character?> getCharacterByImagePath(String path) async {
    final rows =
        await (select(characters)
              ..where((c) => c.imagePath.equals(path) & c.deletedAt.isNull())
              ..orderBy([(c) => OrderingTerm(expression: c.createdAt), (c) => OrderingTerm(expression: c.id)])
              ..limit(1))
            .get();
    return rows.isEmpty ? null : rows.first;
  }

  Future<int> insertCharacter(CharactersCompanion character) async {
    if (!character.id.present) {
      character = character.copyWith(id: Value(_uuid.v4()));
    }
    final result = await into(characters).insert(character);
    await bumpSyncVersion();
    return result;
  }

  Future<bool> updateCharacter(CharactersCompanion character) async {
    final rows = await (update(characters)..where((c) => c.id.equals(character.id.value))).write(character);
    await bumpSyncVersion();
    return rows > 0;
  }

  Future<void> updateCharacterImagePath(String id, String newPath) async {
    await transaction(() async {
      final existing = await getCharacterById(id);
      final fromId = stableGroupIdFrom(existing.imagePath, existing.name);
      final toId = stableGroupIdFrom(newPath, existing.name);
      await (update(characters)..where((c) => c.id.equals(id))).write(CharactersCompanion(imagePath: Value(newPath)));
      if (fromId != toId && fromId.isNotEmpty && toId.isNotEmpty) {
        await rekeyStableCharacterId(fromId, toId);
      }
      await bumpSyncVersion();
    });
  }

  Future<void> rekeyStableCharacterId(String fromId, String toId) async {
    if (fromId == toId || fromId.isEmpty || toId.isEmpty) return;
    await customUpdate(
      'UPDATE objectives SET character_id = ? WHERE character_id = ?',
      variables: [Variable(toId), Variable(fromId)],
      updates: {objectives},
    );
    await customUpdate(
      'UPDATE data_bank_entries SET character_id = ? WHERE character_id = ?',
      variables: [Variable(toId), Variable(fromId)],
      updates: {dataBankEntries},
    );
    await customUpdate(
      'UPDATE message_embeddings SET character_id = ? WHERE character_id = ?',
      variables: [Variable(toId), Variable(fromId)],
      updates: {messageEmbeddings},
    );
    await customUpdate(
      'UPDATE journal_memories SET character_id = ? WHERE character_id = ?',
      variables: [Variable(toId), Variable(fromId)],
      updates: {journalMemories},
    );
    await customUpdate(
      'UPDATE growth_rings SET character_id = ? WHERE character_id = ?',
      variables: [Variable(toId), Variable(fromId)],
      updates: {growthRings},
    );
    await _rekeyJsonIdList('characters', 'memory_sources', fromId, toId);
    await _rekeyJsonIdList('groups', 'character_ids', fromId, toId);
    await _rekeyOriginStableId(fromId, toId);
    await bumpSyncVersion();
  }

  Future<void> _rekeyJsonIdList(String table, String column, String fromId, String toId) async {
    final rows = await customSelect(
      'SELECT id, $column FROM $table '
      "WHERE $column IS NOT NULL AND $column != '[]'",
    ).get();
    for (final row in rows) {
      final raw = row.data[column] as String?;
      if (raw == null || raw.isEmpty) continue;
      try {
        final ids = List<String>.from(jsonDecode(raw));
        var changed = false;
        final next = <String>[];
        for (final id in ids) {
          if (id == fromId) {
            next.add(toId);
            changed = true;
          } else {
            next.add(id);
          }
        }
        if (!changed) continue;
        await customUpdate(
          'UPDATE $table SET $column = ? WHERE id = ?',
          variables: [Variable(jsonEncode(next)), Variable(row.data['id'] as String)],
          updates: table == 'characters' ? {characters} : {groups},
        );
      } catch (e) {
        debugPrint('[DB] Failed to re-key $column in $table: $e');
      }
    }
  }

  Future<void> _rekeyOriginStableId(String fromId, String toId) async {
    final rows = await customSelect('SELECT id, member_state FROM group_members').get();
    for (final row in rows) {
      final raw = row.data['member_state'] as String?;
      if (raw == null || raw.isEmpty) continue;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map || decoded['originStableId'] != fromId) continue;
        decoded['originStableId'] = toId;
        await customUpdate(
          'UPDATE group_members SET member_state = ? WHERE id = ?',
          variables: [Variable(jsonEncode(decoded)), Variable(row.data['id'] as String)],
          updates: {groupMembers},
        );
      } catch (e) {
        debugPrint('[DB] Failed to re-key originStableId: $e');
      }
    }
  }

  Future<void> _cascadeCharacterChildRows(String id) async {
    final charSessions = await (select(sessions)..where((s) => s.characterId.equals(id))).get();
    for (final s in charSessions) {
      await deleteSessionById(s.id);
    }
    await (delete(avatarImages)..where((a) => a.characterId.equals(id))).go();

    final row = await (select(characters)..where((c) => c.id.equals(id))).getSingleOrNull();
    if (row != null) {
      final bankId = stableGroupIdFrom(row.imagePath, row.name);
      if (bankId.isNotEmpty) {
        await deleteDataBankEntriesForCharacter(bankId);
        await deleteObjectivesForCharacter(bankId);
      }
    }
  }

  Future<int> deleteCharacterById(String id) async {
    await _cascadeCharacterChildRows(id);
    final count = await (delete(characters)..where((c) => c.id.equals(id))).go();
    await bumpSyncVersion();
    return count;
  }

  Future<int> softDeleteCharacterById(String id) async {
    await _cascadeCharacterChildRows(id);

    final now = DateTime.now();
    final count = await (update(
      characters,
    )..where((c) => c.id.equals(id))).write(CharactersCompanion(deletedAt: Value(now), updatedAt: Value(now)));
    await bumpSyncVersion();
    return count;
  }

  Future<List<AvatarImage>> getAvatarImagesByCharacterId(String characterId) async {
    return (select(avatarImages)
          ..where((a) => a.characterId.equals(characterId))
          ..orderBy([(a) => OrderingTerm.asc(a.displayOrder)]))
        .get();
  }

  Future<Map<String, List<AvatarImage>>> getAvatarImagesGroupedByCharacter() async {
    final rows = await (select(
      avatarImages,
    )..orderBy([(a) => OrderingTerm.asc(a.characterId), (a) => OrderingTerm.asc(a.displayOrder)])).get();
    final grouped = <String, List<AvatarImage>>{};
    for (final row in rows) {
      (grouped[row.characterId] ??= <AvatarImage>[]).add(row);
    }
    return grouped;
  }

  Future<AvatarImage?> getAvatarById(String id) async {
    return (select(avatarImages)..where((a) => a.id.equals(id))).getSingleOrNull();
  }

  Future<int> countAvatarsForCharacter(String characterId) async {
    final result = await (select(avatarImages)..where((a) => a.characterId.equals(characterId))).get();
    return result.length;
  }

  Future<void> insertAvatar(AvatarImagesCompanion avatar) async {
    await into(avatarImages).insert(avatar);
    await bumpSyncVersion();
  }

  Future<int> deleteAvatar(String id) async {
    final count = await (delete(avatarImages)..where((a) => a.id.equals(id))).go();
    await bumpSyncVersion();
    return count;
  }

  Future<void> updatePrimeAvatarIndex(String characterId, int primeIndex) async {
    await (update(
      characters,
    )..where((c) => c.id.equals(characterId))).write(CharactersCompanion(primeAvatarIndex: Value(primeIndex)));
    await bumpSyncVersion();
  }

  Future<void> updateAvatarLabel(String avatarId, String label) async {
    await (update(avatarImages)..where((a) => a.id.equals(avatarId))).write(AvatarImagesCompanion(label: Value(label)));
    await bumpSyncVersion();
  }
}
