// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The versioned onCreate/onUpgrade migration ladder (schema v1 -> v54).
// EVERY `if (from < N)` block is byte-verbatim from the original
// migration getter. Editing any block is a user-data-corruption risk.
// Steps are split across sibling parts (v2–v26, v27–v39, v40–v54).

part of 'database.dart';

extension _AppDatabaseMigrationLadder on AppDatabase {
  Future<void> _onCreateMigration(Migrator m) async {
    await m.createAll();
    await customStatement(createCharacterVoiceReceipts);
    await customStatement(createCharacterVoiceActivations);
    await customStatement(createCharacterVoiceCreateIntents);
    await customStatement(createCharacterImageRevisionReceipts);
    await _ensureMessageSessionIndex();
    await ensureGrowthTombstoneSchema(ringsAreCurrentShape: true);
    await customInsert(
      'INSERT OR IGNORE INTO sync_meta (id, version, last_modified_at) '
      'VALUES (1, 0, ?)',
      variables: [Variable(DateTime.now().millisecondsSinceEpoch ~/ 1000)],
    );
  }

  Future<void> _onUpgradeMigration(Migrator m, int from, int to) async {
    // Earlier migrations (including v67) call the live group-member writer.
    // Its activation guard needs this independent table before any upgrade writes.
    if (from < 79) await customStatement(createCharacterVoiceActivations);
    await _upgradeThroughV26(m, from, to);
    await _upgradeV27toV39(m, from, to);
    await _upgradeFromV40(m, from, to);
    if (from < 67) await migrateGroupSeedsToMemberCopies(this);
    if (from < 69) {
      try {
        await customStatement('ALTER TABLE growth_state ADD COLUMN kit_seed_state INTEGER NOT NULL DEFAULT 0');
      } catch (_) {}
    }
    if (from < 70) {
      try {
        await customStatement('ALTER TABLE sessions ADD COLUMN bb_enabled INTEGER NOT NULL DEFAULT 1');
      } catch (_) {}
    }
    if (from < 68) {
      for (final c in kGrowthBogeyColumnsV68) {
        try {
          await customStatement('ALTER TABLE growth_rings ADD COLUMN $c');
        } catch (_) {}
      }
      try {
        await customStatement(
          'CREATE TABLE IF NOT EXISTS growth_moments ('
          'id TEXT NOT NULL PRIMARY KEY, '
          'session_id TEXT NOT NULL, '
          'character_id TEXT NOT NULL, '
          'ring_id TEXT, '
          'kind TEXT NOT NULL, '
          'tier TEXT, '
          "created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER)), "
          'seen INTEGER NOT NULL DEFAULT 0'
          ')',
        );
        debugPrint('[DB] v68: growth_moments table ready');
      } catch (e) {
        debugPrint('[DB] v68: growth_moments create skipped: $e');
      }
    }
    if (from < 71) {
      for (final c in kGrowthMomentColumnsV71) {
        try {
          await customStatement('ALTER TABLE growth_moments ADD COLUMN $c');
        } catch (_) {}
      }
    }
    if (from < 72) {
      try {
        await customStatement('ALTER TABLE growth_state ADD COLUMN kit_seen TEXT');
      } catch (e) {
        debugPrint('[DB] v72 kit_seen: $e (the repair pass re-checks)');
      }
    }
    if (from < 73) {
      try {
        await customStatement(
          'ALTER TABLE sessions ADD COLUMN author_note_enabled '
          'INTEGER NOT NULL DEFAULT 1',
        );
      } catch (e) {
        debugPrint('[DB] v73 author_note_enabled: $e (repair re-checks)');
      }
    }
    if (from < 74) {
      try {
        await customStatement(
          'ALTER TABLE sessions ADD COLUMN heat_level '
          'INTEGER NOT NULL DEFAULT 0',
        );
      } catch (e) {
        debugPrint('[DB] v74 heat_level: $e (repair re-checks)');
      }
    }
    if (from < 75) {
      await ensureGrowthTombstoneSchema();
    }
    if (from < 76) {
      // Trust split: eight additive sessions columns. The long-term seed runs
      // only when THIS pass added the column, so a downgrade/re-upgrade never
      // reseeds edited values.
      var ltAdded = false;
      for (final def in kTrustSplitColumnsV76) {
        final colName = def.split(' ').first;
        try {
          await customStatement('ALTER TABLE sessions ADD COLUMN $def');
          if (colName == 'long_term_trust_score') ltAdded = true;
        } catch (e) {
          debugPrint('[DB] v76 $colName: $e (repair re-checks)');
        }
      }
      if (ltAdded) {
        try {
          await customStatement('UPDATE sessions SET long_term_trust_score = MAX(-99, MIN(99, trust_level))');
          debugPrint('[DB] v76: seeded long_term_trust_score from trust_level (once)');
        } catch (e) {
          debugPrint('[DB] v76 seed: $e');
        }
      }
    }
    if (from < 77) await customStatement(createCharacterVoiceReceipts);
    if (from < 78) await customStatement(createCharacterImageRevisionReceipts);
    if (from < 80) await customStatement(createCharacterVoiceCreateIntents);
    if (from < 81) {
      final columns = await customSelect('PRAGMA table_info(sessions)').get();
      if (!columns.any((row) => row.data['name'] == 'inner_life')) {
        await customStatement('ALTER TABLE sessions ADD COLUMN inner_life TEXT');
      }
    }
  }
}
