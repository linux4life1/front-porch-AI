// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Session and message queries (incl. per-chat theme overrides).

part of 'database.dart';

extension AppDatabaseChatQueries on AppDatabase {
  Future<int> countMessagesForSession(String sessionId) async {
    final result = await customSelect(
      'SELECT COUNT(*) AS cnt FROM messages '
      'WHERE session_id = ? AND deleted_at IS NULL',
      variables: [Variable<String>(sessionId)],
    ).getSingle();
    return result.read<int>('cnt');
  }

  Future<Map<String, int>> getMessageCountsPerCharacter() async {
    final result = await customSelect(
      'SELECT s.character_id, COUNT(m.id) AS cnt '
      'FROM sessions s JOIN messages m ON m.session_id = s.id '
      'WHERE s.character_id IS NOT NULL AND s.deleted_at IS NULL AND m.deleted_at IS NULL '
      'AND m.is_user = 1 '
      'GROUP BY s.character_id',
    ).get();
    final map = <String, int>{};
    for (final row in result) {
      final charId = row.read<String>('character_id');
      final count = row.read<int>('cnt');
      map[charId] = count;
    }
    return map;
  }

  Future<Map<String, DateTime>> getLastActivityPerCharacter() async {
    final result = await customSelect(
      'SELECT character_id, MAX(updated_at) AS last_at '
      'FROM sessions '
      'WHERE character_id IS NOT NULL AND deleted_at IS NULL '
      'GROUP BY character_id',
    ).get();
    final map = <String, DateTime>{};
    for (final row in result) {
      final charId = row.read<String>('character_id');
      final lastAt = row.read<DateTime>('last_at');
      map[charId] = lastAt;
    }
    return map;
  }

  Future<Map<String, ({int count, int userCount, String? previewSwipes, int previewIndex})>> getSessionListStats(List<String> sessionIds) async {
    if (sessionIds.isEmpty) return {};
    final placeholders = List.filled(sessionIds.length, '?').join(',');
    final vars = [for (final id in sessionIds) Variable.withString(id)];
    // Count once, then seek to the second live message in each session.
    // Ranking the entire history copies every swipe payload for one preview.
    final rows = await customSelect('''
      WITH counts AS (
        SELECT session_id, COUNT(*) AS cnt, SUM(CASE WHEN is_user = 1 THEN 1 ELSE 0 END) AS user_cnt
        FROM messages WHERE session_id IN ($placeholders) AND deleted_at IS NULL
        GROUP BY session_id
      )
      SELECT counts.*, preview.swipes, preview.swipe_index
      FROM counts LEFT JOIN messages AS preview ON preview.id = (
        SELECT id FROM messages WHERE session_id = counts.session_id AND deleted_at IS NULL
        ORDER BY position LIMIT 1 OFFSET 1
      )
      ''', variables: vars).get();
    return {
      for (final row in rows)
        row.read<String>('session_id'): (
          count: row.read<int>('cnt'),
          userCount: row.read<int>('user_cnt'),
          previewSwipes: row.read<String?>('swipes'),
          previewIndex: row.read<int?>('swipe_index') ?? 0,
        ),
    };
  }

  /// Latest model recorded on a selected reply, not the current backend setting.
  /// Old/imported chats may have no generation metadata at all.
  Future<Map<String, String>> getSessionLastModels(List<String> sessionIds) async {
    if (sessionIds.isEmpty) return {};
    // One indexed reverse walk per requested session. Stop at the first
    // usable model, even when newer replies have no generation metadata.
    final values = List.filled(sessionIds.length, '(?)').join(',');
    final rows = await customSelect(
      '''
      WITH requested(sid) AS (VALUES $values)
      SELECT sid, (
        SELECT COALESCE(
          NULLIF(TRIM(json_extract(fields, '\$.generation.model_name')), ''),
          NULLIF(TRIM(json_extract(fields, '\$.generation.model_filename')), '')
        ) AS model
        FROM (
          SELECT position, COALESCE(
            CASE WHEN json_valid(swipe_metadata) AND swipe_index >= 0
              THEN json_extract(swipe_metadata, '\$[' || swipe_index || ']') END,
            CASE WHEN json_valid(metadata) THEN metadata END
          ) AS fields
          FROM messages WHERE session_id = requested.sid AND deleted_at IS NULL
            AND is_user = 0 AND sender != 'System'
        )
        WHERE json_valid(fields) AND model IS NOT NULL
        ORDER BY position DESC LIMIT 1
      ) AS last_model FROM requested
      ''',
      variables: [for (final id in sessionIds) Variable.withString(id)],
    ).get();
    return {
      for (final row in rows)
        row.read<String>('sid'): ?row.read<String?>('last_model'),
    };
  }

  Future<void> markChatWorldsInitialized(String chatId) async {
    await (update(sessions)..where((t) => t.id.equals(chatId))).write(const SessionsCompanion(worldsInitialized: Value(true)));
  }

  Future<bool> chatWorldsInitialized(String chatId) async {
    final row = await (select(sessions)..where((t) => t.id.equals(chatId))).getSingleOrNull();
    return row?.worldsInitialized ?? false;
  }

  // Drift stores dates at second precision; rowid retains insertion order
  // for sessions created in the same second, including imported string IDs.
  Future<List<Session>> getSessionsForCharacter(String characterId) =>
      (select(sessions)
            ..where((s) => s.characterId.equals(characterId) & s.deletedAt.isNull())
            ..orderBy([(s) => OrderingTerm.desc(s.createdAt), (s) => OrderingTerm.desc(s.rowId)]))
          .get();

  Future<List<Session>> getSessionsForGroup(String groupId) =>
      (select(sessions)
            ..where((s) => s.groupId.equals(groupId) & s.deletedAt.isNull())
            ..orderBy([(s) => OrderingTerm.desc(s.createdAt), (s) => OrderingTerm.desc(s.rowId)]))
          .get();

  Future<Session?> getSessionById(String id) => (select(sessions)..where((s) => s.id.equals(id))).getSingleOrNull();

  Future<int> insertSession(SessionsCompanion session) async {
    final result = await into(sessions).insert(session);
    await bumpSyncVersion();
    return result;
  }

  Future<int> upsertSession(SessionsCompanion session) async {
    final result = await into(sessions).insertOnConflictUpdate(session);
    await bumpSyncVersion();
    return result;
  }

  Future<bool> updateSession(SessionsCompanion session) {
    return patchSession(session);
  }

  Future<bool> patchSession(SessionsCompanion session) async {
    final rows = await (update(sessions)..where((s) => s.id.equals(session.id.value))).write(session);
    await bumpSyncVersion();
    return rows > 0;
  }

  Future<void> setSelectedLookForSession(String sessionId, String? avatarId) =>
      patchSession(SessionsCompanion(id: Value(sessionId), selectedLookAvatarId: Value(avatarId)));

  Future<void> setThemeOverrides(String sessionId, String? themeOverridesJson) async {
    await customUpdate(
      'UPDATE sessions SET theme_overrides = ? WHERE id = ?',
      variables: [Variable(themeOverridesJson), Variable(sessionId)],
      updates: {sessions},
    );
    await bumpSyncVersion();
  }

  Future<String?> getThemeOverrides(String sessionId) async {
    final rows = await customSelect('SELECT theme_overrides FROM sessions WHERE id = ?', variables: [Variable(sessionId)]).get();
    return rows.isNotEmpty ? rows.first.read<String?>('theme_overrides') : null;
  }

  Future<void> setComposerDraft(String sessionId, String? draft) async {
    await customUpdate('UPDATE sessions SET composer_draft = ? WHERE id = ?', variables: [Variable(draft), Variable(sessionId)], updates: {sessions});
    await bumpSyncVersion();
  }

  Future<String?> getComposerDraft(String sessionId) async {
    final rows = await customSelect('SELECT composer_draft FROM sessions WHERE id = ?', variables: [Variable(sessionId)]).get();
    return rows.isNotEmpty ? rows.first.read<String?>('composer_draft') : null;
  }

  Future<bool> sessionExists(String sessionId) async {
    final rows = await customSelect('SELECT 1 FROM sessions WHERE id = ? LIMIT 1', variables: [Variable(sessionId)]).get();
    return rows.isNotEmpty;
  }

  Future<String?> getLastSessionThemeOverrides({String? characterId, String? groupId}) async {
    final column = characterId != null ? 'character_id' : 'group_id';
    final id = characterId ?? groupId;
    if (id == null) return null;
    final rows = await customSelect(
      'SELECT theme_overrides FROM sessions WHERE $column = ? '
      'AND deleted_at IS NULL AND theme_overrides IS NOT NULL '
      'ORDER BY created_at DESC, rowid DESC LIMIT 1',
      variables: [Variable(id)],
    ).get();
    return rows.isNotEmpty ? rows.first.read<String?>('theme_overrides') : null;
  }

  Future<int> deleteSessionById(String id) async {
    await (delete(messages)..where((m) => m.sessionId.equals(id))).go();
    await (delete(journalMemories)..where((j) => j.sessionId.equals(id))).go();
    await withGrowthDeleteCaller('session-delete', () async {
      await (delete(growthRings)..where((g) => g.sessionId.equals(id))).go();
    });
    await (delete(growthState)..where((g) => g.sessionId.equals(id))).go();
    await (delete(growthMoments)..where((g) => g.sessionId.equals(id))).go();
    await deleteEmbeddingsForSession(id);
    await deleteObjectivesForChat(id);
    await (delete(chatWorlds)..where((c) => c.chatId.equals(id))).go();
    await (delete(chatBiomeSpans)..where((c) => c.chatId.equals(id))).go();
    final count = await (delete(sessions)..where((s) => s.id.equals(id))).go();
    await bumpSyncVersion();
    noteSessionsDeleted([id]);
    return count;
  }

  Future<List<Message>> getMessagesForSession(String sessionId) =>
      (select(messages)
            ..where((m) => m.sessionId.equals(sessionId) & m.deletedAt.isNull())
            ..orderBy([(m) => OrderingTerm.asc(m.position)]))
          .get();

  Future<List<Message>> getMessagesTailForSession(String sessionId, int limit) async {
    final rows =
        await (select(messages)
              ..where((m) => m.sessionId.equals(sessionId) & m.deletedAt.isNull())
              ..orderBy([(m) => OrderingTerm.desc(m.position)])
              ..limit(limit))
            .get();
    return rows.reversed.toList();
  }

  Future<List<Message>> getMessagesBeforePosition(String sessionId, int position, {int? limit}) async {
    if (limit == null) {
      return (select(messages)
            ..where((m) => m.sessionId.equals(sessionId) & m.deletedAt.isNull() & m.position.isSmallerThanValue(position))
            ..orderBy([(m) => OrderingTerm.asc(m.position)]))
          .get();
    }
    final newestFirst =
        await (select(messages)
              ..where((m) => m.sessionId.equals(sessionId) & m.deletedAt.isNull() & m.position.isSmallerThanValue(position))
              ..orderBy([(m) => OrderingTerm.desc(m.position)])
              ..limit(limit))
            .get();
    return newestFirst.reversed.toList();
  }

  Future<int> countSessionsForCharacter(String characterId) async {
    final countExp = sessions.id.count();
    final query = selectOnly(sessions)
      ..addColumns([countExp])
      ..where(sessions.characterId.equals(characterId) & sessions.deletedAt.isNull());
    final row = await query.getSingle();
    return row.read(countExp) ?? 0;
  }

  Future<int> deleteMessagesAtPosition(String sessionId, int position) async {
    final count = await (delete(messages)..where((m) => m.sessionId.equals(sessionId) & m.position.equals(position))).go();
    if (count > 0) await bumpSyncVersion();
    return count;
  }

  Future<int> insertMessage(MessagesCompanion message) async {
    if (!message.id.present) {
      message = message.copyWith(id: Value(_uuid.v4()));
    }
    final result = await into(messages).insert(message);
    await bumpSyncVersion();
    return result;
  }

  Future<void> insertMessages(List<MessagesCompanion> msgs) async {
    final withIds = msgs.map((m) => m.id.present ? m : m.copyWith(id: Value(_uuid.v4()))).toList();
    await batch((b) => b.insertAll(messages, withIds));
    await bumpSyncVersion();
  }

  Future<void> upsertMessagesPreservingTail(String sessionId, List<MessagesCompanion> rows) async {
    if (rows.isEmpty) return;
    // Tail-first saves only need IDs in the loaded position range. Keep
    // updates ordered in one transaction, with bounded work per isolate hop.
    var first = rows.first.position.value;
    var last = first;
    for (final row in rows) {
      final pos = row.position.value;
      if (pos < first) first = pos;
      if (pos > last) last = pos;
    }
    final existing =
        await (selectOnly(messages)
              ..addColumns([messages.id, messages.position])
              ..where(messages.sessionId.equals(sessionId) & messages.deletedAt.isNull() & messages.position.isBetweenValues(first, last))
              ..orderBy([OrderingTerm.asc(messages.position)]))
            .get();
    final byPos = {for (final m in existing) m.read(messages.position)!: m.read(messages.id)!};
    final toInsert = <MessagesCompanion>[];
    const chunk = 200;
    await transaction(() async {
      for (var start = 0; start < rows.length; start += chunk) {
        await batch((b) {
          for (var i = start; i < start + chunk && i < rows.length; i++) {
            final row = rows[i];
            final id = byPos[row.position.value];
            if (id == null) {
              toInsert.add(row);
            } else {
              b.update(messages, row, where: (t) => t.id.equals(id));
            }
          }
        });
      }
      if (toInsert.isNotEmpty) await insertMessages(toInsert);
    });
  }

  Future<int> deleteMessagesForSession(String sessionId) async {
    final count = await (delete(messages)..where((m) => m.sessionId.equals(sessionId))).go();
    await bumpSyncVersion();
    return count;
  }

  Future<void> updateMessage(MessagesCompanion message) async {
    await (update(messages)..where((m) => m.id.equals(message.id.value))).write(message);
    await bumpSyncVersion();
  }
}
