// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Versioned onUpgrade steps. EVERY `if (from < N)` block is byte-verbatim
// from the original migration getter. Editing any block is a
// user-data-corruption risk.

part of 'database.dart';

extension _AppDatabaseMigrationEarly on AppDatabase {
  Future<void> _upgradeThroughV26(Migrator m, int from, int to) async {
    if (from < 2) {
      await customStatement(
        'CREATE TABLE IF NOT EXISTS sync_meta ('
        'id INTEGER NOT NULL DEFAULT 1, '
        'version INTEGER NOT NULL DEFAULT 0, '
        'last_modified_at INTEGER NOT NULL DEFAULT 0, '
        'PRIMARY KEY (id))',
      );
      await customInsert(
        'INSERT OR IGNORE INTO sync_meta (id, version, last_modified_at) '
        'VALUES (1, 0, ?)',
        variables: [Variable(DateTime.now().millisecondsSinceEpoch ~/ 1000)],
      );
    }
    if (from < 3) {
      await _migrateToUuids();
    }
    if (from < 4) {
      await customStatement('ALTER TABLE sessions ADD COLUMN summary TEXT');
      await customStatement('ALTER TABLE sessions ADD COLUMN summary_last_index INTEGER');
    }
    if (from < 5) {
      await customStatement(
        'CREATE TABLE IF NOT EXISTS message_embeddings ('
        'id TEXT NOT NULL, '
        'session_id TEXT NOT NULL, '
        'character_id TEXT, '
        'position_start INTEGER NOT NULL, '
        'position_end INTEGER NOT NULL, '
        'content TEXT NOT NULL, '
        'embedding BLOB NOT NULL, '
        'dimensions INTEGER NOT NULL, '
        'created_at INTEGER NOT NULL DEFAULT 0, '
        'PRIMARY KEY (id))',
      );
      try {
        await customStatement("ALTER TABLE characters ADD COLUMN memory_sources TEXT NOT NULL DEFAULT '[]'");
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 6) {
      try {
        await customStatement("ALTER TABLE personas ADD COLUMN learned_facts TEXT NOT NULL DEFAULT '[]'");
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 7) {
      await customStatement(
        'CREATE TABLE IF NOT EXISTS data_bank_entries ('
        'id TEXT NOT NULL, '
        'character_id TEXT NOT NULL, '
        'title TEXT NOT NULL, '
        'content TEXT NOT NULL, '
        'embedding BLOB, '
        'dimensions INTEGER NOT NULL DEFAULT 0, '
        'created_at INTEGER NOT NULL DEFAULT 0, '
        'PRIMARY KEY (id))',
      );
    }
    if (from < 8) {
      await customStatement(
        'CREATE TABLE IF NOT EXISTS objectives ('
        'id TEXT NOT NULL, '
        'character_id TEXT NOT NULL, '
        'objective TEXT NOT NULL, '
        'tasks TEXT NOT NULL DEFAULT \'[]\', '
        'active INTEGER NOT NULL DEFAULT 1, '
        'check_frequency INTEGER NOT NULL DEFAULT 3, '
        'injection_depth INTEGER NOT NULL DEFAULT 4, '
        'created_at INTEGER NOT NULL DEFAULT 0, '
        'PRIMARY KEY (id))',
      );
    }
    if (from < 9) {
      try {
        await customStatement("ALTER TABLE objectives ADD COLUMN injection_depth INTEGER NOT NULL DEFAULT 4");
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 10) {
      try {
        await customStatement("ALTER TABLE characters ADD COLUMN evolved_personality TEXT NOT NULL DEFAULT ''");
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement("ALTER TABLE characters ADD COLUMN evolved_scenario TEXT NOT NULL DEFAULT ''");
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement("ALTER TABLE characters ADD COLUMN evolution_count INTEGER NOT NULL DEFAULT 0");
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 11) {
      await customStatement(
        'CREATE TABLE IF NOT EXISTS story_projects ('
        'id TEXT NOT NULL, '
        'title TEXT NOT NULL DEFAULT \'Untitled Story\', '
        'data TEXT NOT NULL, '
        'created_at INTEGER NOT NULL DEFAULT 0, '
        'updated_at INTEGER NOT NULL DEFAULT 0, '
        'deleted_at INTEGER, '
        'PRIMARY KEY (id))',
      );
    }
    if (from < 12) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN affection_score INTEGER NOT NULL DEFAULT 0');
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN relationship_tier INTEGER NOT NULL DEFAULT 2');
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN relationship_enabled INTEGER NOT NULL DEFAULT 0');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 13) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN realism_enabled INTEGER NOT NULL DEFAULT 0');
        await customStatement('UPDATE sessions SET realism_enabled = relationship_enabled');
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN short_term_mood INTEGER NOT NULL DEFAULT 0');
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN mood_decay_counter INTEGER NOT NULL DEFAULT 0');
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement("ALTER TABLE sessions ADD COLUMN character_emotion TEXT NOT NULL DEFAULT ''");
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement("ALTER TABLE sessions ADD COLUMN emotion_intensity TEXT NOT NULL DEFAULT ''");
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement("ALTER TABLE sessions ADD COLUMN time_of_day TEXT NOT NULL DEFAULT 'morning'");
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN day_count INTEGER NOT NULL DEFAULT 1');
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN nsfw_cooldown_enabled INTEGER NOT NULL DEFAULT 0');
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN cooldown_turns_remaining INTEGER NOT NULL DEFAULT 0');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 14) {
      try {
        await customStatement('ALTER TABLE messages ADD COLUMN metadata TEXT');
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement('ALTER TABLE messages ADD COLUMN swipe_metadata TEXT');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 15) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN arousal_level INTEGER NOT NULL DEFAULT 0');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 16) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN long_term_score INTEGER NOT NULL DEFAULT 0');
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN long_term_tier INTEGER NOT NULL DEFAULT 0');
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN turns_since_long_term_check INTEGER NOT NULL DEFAULT 0');
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN short_term_deltas_summary INTEGER NOT NULL DEFAULT 0');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 17) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN trust_level INTEGER NOT NULL DEFAULT 0');
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement("ALTER TABLE sessions ADD COLUMN active_fixation TEXT NOT NULL DEFAULT ''");
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN fixation_lifespan INTEGER NOT NULL DEFAULT 0');
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement("ALTER TABLE sessions ADD COLUMN spatial_stance TEXT NOT NULL DEFAULT ''");
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 18) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN trust_repair_pending INTEGER NOT NULL DEFAULT 0');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 19) {
      try {
        await customStatement("ALTER TABLE sessions ADD COLUMN evolved_personality TEXT NOT NULL DEFAULT ''");
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement("ALTER TABLE sessions ADD COLUMN evolved_scenario TEXT NOT NULL DEFAULT ''");
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN evolution_count INTEGER NOT NULL DEFAULT 0');
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement("ALTER TABLE sessions ADD COLUMN group_evolved_personalities TEXT NOT NULL DEFAULT '{}'");
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement("ALTER TABLE sessions ADD COLUMN group_evolved_scenarios TEXT NOT NULL DEFAULT '{}'");
      } catch (_) {
        /* no-op */
      }
      try {
        final evolvedChars = await customSelect(
          "SELECT id, evolved_personality, evolved_scenario, evolution_count "
          "FROM characters "
          "WHERE (evolved_personality != '' OR evolved_scenario != '') "
          "AND deleted_at IS NULL",
        ).get();
        for (final row in evolvedChars) {
          final charId = row.read<String>('id');
          final ep = row.read<String>('evolved_personality');
          final es = row.read<String>('evolved_scenario');
          final ec = row.read<int>('evolution_count');
          await customUpdate(
            'UPDATE sessions SET evolved_personality = ?, evolved_scenario = ?, evolution_count = ? '
            'WHERE character_id = ? AND deleted_at IS NULL',
            variables: [Variable(ep), Variable(es), Variable(ec), Variable(charId)],
            updates: {sessions},
          );
          debugPrint('[DB] v19 migration: copied evolution data for character $charId to their sessions');
        }
      } catch (e) {
        debugPrint('[DB] v19 migration: data copy failed (non-fatal): $e');
      }
    }
    if (from < 20) {
      try {
        await customStatement('ALTER TABLE objectives ADD COLUMN is_primary INTEGER NOT NULL DEFAULT 1');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 21) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN chaos_mode_enabled INTEGER NOT NULL DEFAULT 0');
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN chaos_pressure INTEGER NOT NULL DEFAULT 0');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 22) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN generation_settings TEXT');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 23) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN passage_of_time_enabled INTEGER NOT NULL DEFAULT 1');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 24) {
      try {
        await customStatement("ALTER TABLE characters ADD COLUMN prime_avatar_index INTEGER NOT NULL DEFAULT 1");
      } catch (_) {
        /* no-op */
      }
      await customStatement(
        'CREATE TABLE IF NOT EXISTS avatar_images ('
        'id TEXT NOT NULL, '
        'character_id TEXT NOT NULL, '
        'filename TEXT NOT NULL, '
        'label TEXT, '
        'display_order INTEGER NOT NULL DEFAULT 0, '
        'created_at INTEGER NOT NULL DEFAULT 0, '
        'PRIMARY KEY (id))',
      );
    }
    if (from < 25) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN user_persona_id TEXT');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 26) {
      try {
        await customStatement("UPDATE personas SET persona = COALESCE(NULLIF(persona, ''), description) WHERE description != ''");
        await customStatement('ALTER TABLE personas DROP COLUMN description');
      } catch (_) {
        /* no-op */
      }
    }
  }
}
