// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Versioned onUpgrade steps. EVERY `if (from < N)` block is byte-verbatim
// from the original migration getter. Editing any block is a
// user-data-corruption risk.

part of 'database.dart';

extension _AppDatabaseMigrationLate on AppDatabase {
  Future<void> _upgradeFromV40(Migrator m, int from, int to) async {
    if (from < 40) {
      await _migrateLivingWorldsV40();
    }
    if (from < 41) {
      try {
        await customStatement('ALTER TABLE worlds ADD COLUMN place_traits TEXT');
        debugPrint('[DB] v41: added worlds.place_traits');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 43) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN worlds_initialized INTEGER NOT NULL DEFAULT 0');
        debugPrint('[DB] v43: added sessions.worlds_initialized');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 42) {
      try {
        await customStatement('ALTER TABLE groups ADD COLUMN folder_id TEXT');
        debugPrint('[DB] v42: added groups.folder_id');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 44) {
      await migrateSessionsContextBudgetV44(this);
    }
    if (from < 45) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN objectives_enabled INTEGER NOT NULL DEFAULT 1');
        debugPrint('[DB] v45: added sessions.objectives_enabled');
      } catch (_) {
        /* no-op */
      }
    }

    if (from < 46) {
      try {
        await customStatement('ALTER TABLE objectives ADD COLUMN served_ambition TEXT');
        debugPrint('[DB] v46: added objectives.served_ambition');
      } catch (_) {
        /* no-op */
      }
    }

    if (from < 47) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN pockets TEXT');
        debugPrint('[DB] v47: added sessions.pockets');
      } catch (_) {
        /* no-op */
      }
    }

    if (from < 48) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN today_objective_id TEXT');
        debugPrint('[DB] v48: added sessions.today_objective_id');
      } catch (_) {
        /* no-op */
      }
    }

    if (from < 49) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN with_user INTEGER');
        debugPrint('[DB] v49: added sessions.with_user');
      } catch (_) {
        /* no-op */
      }
    }

    if (from < 50) {
      try {
        await customStatement('ALTER TABLE personas ADD COLUMN birthday TEXT');
        debugPrint('[DB] v50: added personas.birthday');
      } catch (_) {
        /* no-op */
      }
    }

    if (from < 51) {
      try {
        await customStatement('ALTER TABLE worlds ADD COLUMN climate_enabled INTEGER NOT NULL DEFAULT 1');
        debugPrint('[DB] v51: added worlds.climate_enabled');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 52) {
      final addedNow = await _tryAddChatWorldsIsPrimary();
      if (addedNow) {
        await _backfillChatWorldsIsPrimary();
      } else {
        debugPrint(
          '[DB] v52: is_primary already present — skipping backfill '
          '(re-entry after a rollback)',
        );
      }
    }
    if (from < 53) {
      try {
        await customStatement(
          'ALTER TABLE sessions ADD COLUMN '
          'passage_of_time_gate_migrated INTEGER NOT NULL DEFAULT 0',
        );
        debugPrint('[DB] v53: added sessions.passage_of_time_gate_migrated');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 54) {
      await customStatement('''
        UPDATE growth_rings SET created_at = MIN(
          COALESCE(
            NULLIF((SELECT MIN(m.updated_at) FROM messages m
                    WHERE m.session_id = growth_rings.session_id
                      AND m.position = CAST(
                        CASE WHEN json_valid(growth_rings.source_message_ids)
                          THEN json_extract(
                            growth_rings.source_message_ids, '\$[0]')
                        END AS INTEGER)
                      AND m.updated_at > 0), 0),
            NULLIF(growth_rings.last_reinforced_at, 0),
            NULLIF((SELECT s.created_at FROM sessions s
                    WHERE s.id = growth_rings.session_id), 0),
            CAST(strftime('%s', 'now') AS INTEGER)
          ),
          COALESCE(NULLIF(growth_rings.last_reinforced_at, 0), 9223372036854775807),
          COALESCE(NULLIF(growth_rings.updated_at, 0), 9223372036854775807)
        )
        WHERE created_at = 0
      ''');
      await customStatement(
        'UPDATE growth_rings SET last_reinforced_at = created_at '
        'WHERE last_reinforced_at = 0',
      );
      await customStatement(
        'UPDATE growth_rings SET updated_at = MAX(created_at, last_reinforced_at) '
        'WHERE updated_at = 0',
      );
      debugPrint('[DB] v54: backfilled growth_rings timestamps');
    }
    if (from < 55) {
      for (final ddl in const [
        'ALTER TABLE sessions ADD COLUMN refractory_minutes_remaining INTEGER',
        'ALTER TABLE sessions ADD COLUMN refractory_minutes_total INTEGER',
        'ALTER TABLE sessions ADD COLUMN refractory_opened INTEGER',
      ]) {
        try {
          await customStatement(ddl);
          debugPrint('[DB] v55: $ddl');
        } catch (_) {
          /* no-op */
        }
      }
    }
    if (from < 56) {
      try {
        await customStatement(
          'ALTER TABLE sessions ADD COLUMN '
          'chaos_nsfw_enabled INTEGER NOT NULL DEFAULT 0',
        );
        debugPrint('[DB] v56: added sessions.chaos_nsfw_enabled');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 57) {
      for (final ddl in const [
        "ALTER TABLE sessions ADD COLUMN emotion_cause TEXT NOT NULL DEFAULT ''",
        'ALTER TABLE sessions ADD COLUMN emotion_held_turns '
            'INTEGER NOT NULL DEFAULT 0',
      ]) {
        try {
          await customStatement(ddl);
          debugPrint('[DB] v57: $ddl');
        } catch (_) {
          /* no-op */
        }
      }
    }
    if (from < 58) {
      for (final ddl in const [
        'ALTER TABLE objectives ADD COLUMN origin TEXT',
        'ALTER TABLE objectives ADD COLUMN status TEXT',
        'ALTER TABLE objectives ADD COLUMN ended_at INTEGER',
      ]) {
        try {
          await customStatement(ddl);
          debugPrint('[DB] v58: $ddl');
        } catch (_) {
          /* no-op */
        }
      }
      await customStatement(
        "UPDATE objectives SET origin = CASE WHEN served_ambition IS NOT NULL "
        "THEN 'character' ELSE 'user' END WHERE origin IS NULL",
      );
    }
    if (from < 59) {
      for (final ddl in const ['ALTER TABLE sessions ADD COLUMN refractory_soft INTEGER', 'ALTER TABLE sessions ADD COLUMN refractory_peaks TEXT']) {
        try {
          await customStatement(ddl);
          debugPrint('[DB] v59: $ddl');
        } catch (_) {
          /* no-op */
        }
      }
    }
    if (from < 60) {
      for (final ddl in const [
        'ALTER TABLE sessions ADD COLUMN refractory_tail_minutes INTEGER',
        'ALTER TABLE sessions ADD COLUMN refractory_tail_total INTEGER',
      ]) {
        try {
          await customStatement(ddl);
          debugPrint('[DB] v60: $ddl');
        } catch (_) {
          /* no-op */
        }
      }
    }
    if (from < 61) {
      try {
        await customStatement('ALTER TABLE worlds ADD COLUMN parent_world_id TEXT');
        debugPrint('[DB] v61: added worlds.parent_world_id');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 62) {
      try {
        await customStatement('ALTER TABLE groups ADD COLUMN lore_world_ids TEXT');
        debugPrint('[DB] v62: added groups.lore_world_ids');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 63) {
      try {
        await customStatement('ALTER TABLE characters ADD COLUMN lore_world_names TEXT');
        debugPrint('[DB] v63: added characters.lore_world_names');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 64) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN pockets_enabled INTEGER');
        debugPrint('[DB] v64: added sessions.pockets_enabled');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 65) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN composer_draft TEXT');
        debugPrint('[DB] v65: added sessions.composer_draft');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 66) {
      for (final c in kGroupEditorColumnsV66) {
        try {
          await customStatement('ALTER TABLE groups ADD COLUMN $c');
        } catch (_) {
          /* no-op */
        }
      }
    }
  }

  Future<bool> _tryAddChatWorldsIsPrimary() async {
    try {
      await customStatement(
        'ALTER TABLE chat_worlds ADD COLUMN is_primary '
        'INTEGER NOT NULL DEFAULT 0',
      );
      debugPrint('[DB] v52: added chat_worlds.is_primary');
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _backfillChatWorldsIsPrimary() async {
    try {
      await customStatement(
        'UPDATE chat_worlds '
        'SET is_primary = 1 '
        'WHERE id IN ('
        '  SELECT cw.id '
        '  FROM chat_worlds cw '
        '  INNER JOIN worlds w ON w.id = cw.world_id '
        '  WHERE w.climate_enabled = 1 '
        '    AND cw.id = ('
        '      SELECT cw2.id '
        '      FROM chat_worlds cw2 '
        '      INNER JOIN worlds w2 ON w2.id = cw2.world_id '
        '      WHERE cw2.chat_id = cw.chat_id '
        '        AND w2.climate_enabled = 1 '
        '      ORDER BY cw2.sort_order ASC, cw2.id ASC '
        '      LIMIT 1'
        '    )'
        ')',
      );
      debugPrint('[DB] v52: backfilled chat_worlds.is_primary');
    } catch (e) {
      debugPrint('[DB] v52: is_primary backfill skipped: $e');
    }
  }
}
