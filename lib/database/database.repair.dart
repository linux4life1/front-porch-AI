// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Always-on schema repair + integrity machinery (see _repairMissingSchemaColumns docs).

part of 'database.dart';

extension AppDatabaseMaintenance on AppDatabase {
  Future<bool> integrityCheck() async {
    try {
      final result = await customSelect('PRAGMA quick_check').get();
      if (result.isNotEmpty && result.first.data.values.first == 'ok') {
        debugPrint('[DB] Integrity check passed');
        return true;
      }
      debugPrint('[DB] Integrity check FAILED: ${result.map((r) => r.data).toList()}');
      return false;
    } catch (e) {
      debugPrint('[DB] Integrity check error: $e');
      return false;
    }
  }

  Future<bool> hasNoUserContent() async {
    try {
      final row = await customSelect(
        'SELECT (SELECT COUNT(*) FROM characters) '
        '+ (SELECT COUNT(*) FROM sessions) '
        '+ (SELECT COUNT(*) FROM groups) AS n',
      ).getSingle();
      return (row.data['n'] as int? ?? 0) == 0;
    } catch (e) {
      debugPrint('[DB] Could not count library content: $e');
      return false;
    }
  }

  Future<void> _repairMissingSchemaColumns() async {
    final stopwatch = Stopwatch()..start();
    bool anyRepairDone = false;
    // These recovery journals are custom tables outside Drift's generated schema.
    await customStatement(createCharacterVoiceReceipts);
    await customStatement(createCharacterImageRevisionReceipts);
    await customStatement(createCharacterVoiceActivations);
    await customStatement(createCharacterVoiceCreateIntents);

    for (final entry in kSchemaRepairColumns.entries) {
      final table = entry.key;
      final expectedDefs = entry.value;

      final existing = await _getExistingColumnNames(table);
      if (existing.isEmpty) {
        continue;
      }

      final missingDefs = <String>[];
      for (final def in expectedDefs) {
        final colName = def.split(' ').first;
        if (!existing.contains(colName)) {
          missingDefs.add(def);
        }
      }

      if (missingDefs.isNotEmpty) {
        if (!anyRepairDone) {
          await _createPreRepairBackup();
          anyRepairDone = true;
        }

        for (final def in missingDefs) {
          final colName = def.split(' ').first;
          try {
            final sql = 'ALTER TABLE $table ADD COLUMN $def';
            await customStatement(sql);
            debugPrint('[DB] Schema repair: added $table.$colName (recovered from incomplete past migration)');
            if (table == 'chat_worlds' && colName == 'is_primary') {
              await _backfillChatWorldsIsPrimary();
            }
            if (table == 'sessions' && colName == 'long_term_trust_score') {
              await _seedLongTermTrustFromTrustLevel();
            }
          } catch (e) {
            debugPrint('[DB] Schema repair: FAILED to add $table.$colName — $e (app will continue; some features may be limited until manual intervention)');
          }
        }
      }
    }

    stopwatch.stop();
    if (anyRepairDone) {
      debugPrint('[DB] Schema repair completed in ${stopwatch.elapsedMilliseconds}ms — your database is now consistent with app v32+ expectations');
    }

    try {
      final hasMembersTable = await customSelect("SELECT name FROM sqlite_master WHERE type='table' AND name='group_members'").get();
      if (hasMembersTable.isEmpty) {
        if (!anyRepairDone) {
          await _createPreRepairBackup();
          anyRepairDone = true;
        }
        await customStatement('''
          CREATE TABLE IF NOT EXISTS group_members (
            -- v33+ table (GroupMembers Dart docs): strict UUID PKs + private-avatar semantics only. No legacy characterIds.
            id TEXT NOT NULL PRIMARY KEY,
            group_id TEXT NOT NULL,
            name TEXT NOT NULL,
            description TEXT NOT NULL DEFAULT '',
            personality TEXT NOT NULL DEFAULT '',
            scenario TEXT NOT NULL DEFAULT '',
            first_message TEXT NOT NULL DEFAULT '',
            mes_example TEXT NOT NULL DEFAULT '',
            system_prompt TEXT NOT NULL DEFAULT '',
            post_history_instructions TEXT NOT NULL DEFAULT '',
            alternate_greetings TEXT NOT NULL DEFAULT '[]',
            tags TEXT NOT NULL DEFAULT '[]',
            avatar_filename TEXT,
            tts_voice TEXT,
            lorebook TEXT,
            world_names TEXT NOT NULL DEFAULT '[]',
            front_porch_extensions TEXT,
            raw_extensions TEXT,
            member_state TEXT NOT NULL DEFAULT '{}',
            created_at INTEGER NOT NULL DEFAULT 0,
            updated_at INTEGER NOT NULL DEFAULT 0
          )
        ''');
        debugPrint('[DB] Schema repair: created group_members table (decoupled group characters; v33+ contract)');
      }
    } catch (e) {
      debugPrint('[DB] Schema repair: FAILED to ensure group_members table — $e (continuing; groups may be limited)');
    }

    try {
      final res = await customSelect('SELECT COUNT(*) as cnt FROM group_members gm LEFT JOIN groups g ON gm.group_id = g.id WHERE g.id IS NULL').get();
      final cnt = res.isNotEmpty ? (res.first.data['cnt'] as int? ?? 0) : 0;
      if (cnt > 0) {
        debugPrint('[DB] WARNING: $cnt orphaned group_members row(s) with no matching group (pre-v33 DB integrity issue)');
      }
    } catch (_) {}

    if (anyRepairDone) {
      debugPrint('[DB] Schema repair (including new tables) completed in ${stopwatch.elapsedMilliseconds}ms total');
    }
    await ensureGrowthTombstoneSchema();
    await _ensureMessageSessionIndex();
  }

  Future<void> _ensureMessageSessionIndex() async {
    try {
      final sw = Stopwatch()..start();
      await customStatement(
        'CREATE INDEX IF NOT EXISTS messages_session_position '
        'ON messages (session_id, position)',
      );
      if (sw.elapsedMilliseconds > 50) {
        debugPrint(
          '[DB] messages_session_position ready in '
          '${sw.elapsedMilliseconds}ms',
        );
      }
    } catch (e) {
      debugPrint('[DB] messages_session_position skipped: $e');
    }
  }

  Future<Set<String>> _getExistingColumnNames(String tableName) async {
    try {
      final result = await customSelect('PRAGMA table_info($tableName)').get();
      return result.map((row) => row.data['name'] as String?).where((name) => name != null && name.isNotEmpty).cast<String>().toSet();
    } catch (e) {
      debugPrint('[DB] Could not PRAGMA table_info for $tableName (table may be very old or locked): $e');
      return <String>{};
    }
  }

  Future<void> _createPreRepairBackup() async {
    try {
      final path = AppDatabase.dbFilePath;
      if (path == null) return;
      final dbFile = File(path);
      if (!await dbFile.exists()) return;

      final ts = DateTime.now().toIso8601String().replaceAll(':', '-').replaceAll('.', '-');
      final backupPath = '$path.pre-schema-repair-$ts';
      await dbFile.copy(backupPath);
      debugPrint('[DB] SAFETY BACKUP created before schema repair: $backupPath');
      debugPrint(
        '[DB] If anything ever goes wrong, you can rename this file back to front_porch.db to restore your exact previous state (all chats, objectives, groups, etc.).',
      );
    } catch (e) {
      debugPrint('[DB] Could not create pre-repair backup (non-fatal — repair will still attempt): $e');
    }
  }

  /// One-time seed for the v76 trust split, run only when this repair pass
  /// added `sessions.long_term_trust_score` (same contract as the migration's
  /// `ltAdded` flag): edited values are never reseeded.
  Future<void> _seedLongTermTrustFromTrustLevel() async {
    try {
      await customStatement('UPDATE sessions SET long_term_trust_score = MAX(-99, MIN(99, trust_level))');
      debugPrint('[DB] Schema repair: seeded long_term_trust_score from trust_level (once)');
    } catch (e) {
      debugPrint('[DB] Schema repair: long_term_trust_score seed failed — $e');
    }
  }

  Future<void> ensureSchemaIsRepaired() => _repairMissingSchemaColumns();
}
