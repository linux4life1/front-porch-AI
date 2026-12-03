// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Versioned onUpgrade steps. EVERY `if (from < N)` block is byte-verbatim
// from the original migration getter. Editing any block is a
// user-data-corruption risk.

part of 'database.dart';

extension _AppDatabaseMigrationMid on AppDatabase {
  Future<void> _upgradeV27toV39(Migrator m, int from, int to) async {
    if (from < 27) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN needs_sim_enabled INTEGER NOT NULL DEFAULT 0');
        await customStatement('ALTER TABLE sessions ADD COLUMN needs_vector TEXT');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 28) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN start_day_of_week INTEGER NOT NULL DEFAULT 0');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 29) {
      try {
        await customStatement('ALTER TABLE objectives ADD COLUMN chat_id TEXT');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 30) {
      try {
        await customStatement('ALTER TABLE groups ADD COLUMN default_member_realism_state TEXT NOT NULL DEFAULT "{}"');
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN group_realism_state TEXT NOT NULL DEFAULT "{}"');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 31) {
      try {
        await customStatement('ALTER TABLE groups ADD COLUMN chaos_mode_enabled INTEGER NOT NULL DEFAULT 0');
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement('ALTER TABLE groups ADD COLUMN chaos_nsfw_enabled INTEGER NOT NULL DEFAULT 0');
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement("ALTER TABLE groups ADD COLUMN group_lorebook TEXT NOT NULL DEFAULT ''");
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement("ALTER TABLE groups ADD COLUMN world_ids TEXT NOT NULL DEFAULT '[]'");
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement('ALTER TABLE groups ADD COLUMN inherit_character_lorebooks INTEGER NOT NULL DEFAULT 1');
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement('ALTER TABLE groups ADD COLUMN baseline_realism_state TEXT NOT NULL DEFAULT "{}"');
      } catch (_) {
        /* no-op */
      }
    }

    if (from < 32) {
      try {
        await customStatement('ALTER TABLE groups ADD COLUMN character_system_prompts TEXT NOT NULL DEFAULT "{}"');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 33) {
      await customStatement('''
          CREATE TABLE IF NOT EXISTS web_auth_credentials (
            id TEXT NOT NULL PRIMARY KEY,
            username TEXT NOT NULL,
            password_hash TEXT NOT NULL,
            totp_secret TEXT,
            totp_enabled INTEGER NOT NULL DEFAULT 0,
            recovery_codes TEXT,
            created_at INTEGER NOT NULL DEFAULT 0,
            updated_at INTEGER NOT NULL DEFAULT 0
          )
        ''');
      await customStatement('''
          CREATE TABLE IF NOT EXISTS web_auth_sessions (
            id TEXT NOT NULL PRIMARY KEY,
            token_hash TEXT NOT NULL,
            user_id TEXT NOT NULL,
            created_at INTEGER NOT NULL DEFAULT 0,
            last_seen_at INTEGER NOT NULL DEFAULT 0,
            expires_at INTEGER NOT NULL DEFAULT 0,
            user_agent TEXT,
            ip TEXT,
            revoked INTEGER NOT NULL DEFAULT 0
          )
        ''');
    }
    if (from < 34) {
      try {
        await customStatement('ALTER TABLE groups ADD COLUMN stable_id TEXT');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 35) {
      await customStatement('''
          CREATE TABLE IF NOT EXISTS journal_memories (
            id TEXT NOT NULL PRIMARY KEY,
            session_id TEXT NOT NULL,
            character_id TEXT NOT NULL,
            source_message_ids TEXT,
            content TEXT NOT NULL,
            category TEXT NOT NULL DEFAULT 'moment',
            emotion_label TEXT,
            emotion_intensity TEXT,
            original_emotion_label TEXT,
            heat REAL NOT NULL DEFAULT 1.0,
            access_count INTEGER NOT NULL DEFAULT 0,
            pinned INTEGER NOT NULL DEFAULT 0,
            embedding BLOB,
            dimensions INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL DEFAULT 0,
            last_accessed_at INTEGER NOT NULL DEFAULT 0,
            updated_at INTEGER NOT NULL DEFAULT 0,
            metadata TEXT
          )
        ''');
      await customStatement(
        'CREATE INDEX IF NOT EXISTS journal_memories_session_character '
        'ON journal_memories (session_id, character_id)',
      );
    }
    if (from < 36) {
      await customStatement('''
          CREATE TABLE IF NOT EXISTS growth_rings (
            id TEXT NOT NULL PRIMARY KEY,
            session_id TEXT NOT NULL,
            character_id TEXT NOT NULL,
            content TEXT NOT NULL,
            category TEXT NOT NULL DEFAULT 'trait',
            strength REAL NOT NULL DEFAULT 0.3,
            pinned INTEGER NOT NULL DEFAULT 0,
            retired INTEGER NOT NULL DEFAULT 0,
            source_message_ids TEXT,
            created_at INTEGER NOT NULL DEFAULT 0,
            last_reinforced_at INTEGER NOT NULL DEFAULT 0,
            updated_at INTEGER NOT NULL DEFAULT 0,
            metadata TEXT
          )
        ''');
      await customStatement(
        'CREATE INDEX IF NOT EXISTS growth_rings_session_character '
        'ON growth_rings (session_id, character_id)',
      );
      await customStatement('''
          CREATE TABLE IF NOT EXISTS growth_state (
            session_id TEXT NOT NULL PRIMARY KEY,
            cursor INTEGER NOT NULL DEFAULT 0
          )
        ''');
    }
    if (from < 37) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN selected_look_avatar_id TEXT');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 38) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN story_clock TEXT');
      } catch (_) {
        /* no-op */
      }
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN story_start_date TEXT');
      } catch (_) {
        /* no-op */
      }
    }
    if (from < 39) {
      final worldsCols = await _getExistingColumnNames('worlds');
      final alreadyPastV39 = worldsCols.contains('inject_description') || worldsCols.contains('biome_json');
      if (alreadyPastV39) {
        debugPrint(
          '[DB] v39: gen-overrides heal skipped — this database has '
          'already been upgraded past v39 (re-entry after a rollback); '
          "per-chat sampler settings are the user's and stay put",
        );
      } else {
        try {
          final healed = await healBledSessionGenOverrides(this);
          if (healed > 0) {
            debugPrint(
              '[DB] v39: cleared bled generation overrides '
              'from $healed session(s)',
            );
          }
        } catch (e) {
          debugPrint('[DB] v39 gen-overrides heal failed: $e');
        }
      }
    }
  }
}
