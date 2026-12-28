// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// v75 -> v76 trust split: eight additive sessions columns, a one-time seed of
// long_term_trust_score from trust_level (clamped ±99), and no reseed on
// reopen or downgrade/re-upgrade (edited values survive).

import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/database/database.dart';

const _trustValues = <int>[85, -40, 0, 95, -250, 900];
const _expectedSeeds = <int>[85, -40, 0, 95, -99, 99];

const _v76Columns = <String>[
  'long_term_trust_score',
  'turns_since_trust_check',
  'turns_since_trust_decay_check',
  'turns_since_trust_change',
  'trust_cap_level',
  'trust_breach_level',
  'turns_since_trust_breach',
  'trust_cap_hostility',
];

class _Open implements QueryExecutorUser {
  @override
  int get schemaVersion => 1;
  @override
  Future<void> beforeOpen(QueryExecutor executor, OpeningDetails details) => Future.value();
}

/// Builds a minimal schema-75 file DB: one sessions table with trust_level
/// rows, nothing else. Drift opens it and runs the v76 migration and later additions.
Future<File> _writeV75Fixture(String path) async {
  final file = File(path);
  if (file.existsSync()) file.deleteSync();
  final raw = NativeDatabase(file, enableMigrations: false);
  await raw.ensureOpen(_Open());
  await raw.runCustom('CREATE TABLE sessions (id TEXT NOT NULL PRIMARY KEY, trust_level INTEGER NOT NULL DEFAULT 0)');
  for (var i = 0; i < _trustValues.length; i++) {
    await raw.runCustom("INSERT INTO sessions (id, trust_level) VALUES ('chat-$i', ${_trustValues[i]})");
  }
  await raw.runCustom('PRAGMA user_version = 75');
  await raw.close();
  return file;
}

/// Resets user_version so the migration ladder runs again on a migrated file.
Future<void> _resetUserVersion(String path, int version) async {
  final raw = NativeDatabase(File(path), enableMigrations: false);
  await raw.ensureOpen(_Open());
  await raw.runCustom('PRAGMA user_version = $version');
  await raw.close();
}

Future<Map<String, int>> _readTrustRows(AppDatabase db) async {
  final rows = await db.customSelect('SELECT id, trust_level, long_term_trust_score FROM sessions').get();
  return {for (final r in rows) r.data['id'] as String: r.data['long_term_trust_score'] as int};
}

Future<List<String>> _sessionColumns(AppDatabase db) async {
  final cols = await db.customSelect('PRAGMA table_info(sessions)').get();
  return [for (final c in cols) c.data['name'] as String];
}

Future<int> _userVersion(AppDatabase db) async {
  final row = await db.customSelect('PRAGMA user_version').getSingle();
  return row.data.values.first as int;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a v75 library gains the v76 columns and their one-time seed', () async {
    final dir = Directory.systemTemp.createTempSync('fpai_v76_');
    final work = '${dir.path}/library.db';
    await _writeV75Fixture(work);

    var db = AppDatabase.forReunification(File(work));
    expect(db.schemaVersion, greaterThanOrEqualTo(76));
    expect(await _userVersion(db), db.schemaVersion, reason: 'schemaVersion bump drives onUpgrade');

    final cols = await _sessionColumns(db);
    for (final c in _v76Columns) {
      expect(cols, contains(c), reason: 'sessions.$c added by the v76 migration');
    }

    final seeds = await _readTrustRows(db);
    for (var i = 0; i < _trustValues.length; i++) {
      expect(seeds['chat-$i'], _expectedSeeds[i], reason: 'long_term_trust_score seeded from trust_level ${_trustValues[i]}');
    }

    // Counters default to 0; the breach clock defaults to 999 ("long ago").
    final counters = await db
        .customSelect(
          'SELECT turns_since_trust_check, turns_since_trust_decay_check, turns_since_trust_change, '
          'trust_cap_level, trust_breach_level, turns_since_trust_breach, trust_cap_hostility FROM sessions',
        )
        .get();
    for (final r in counters) {
      expect(r.data['turns_since_trust_check'], 0);
      expect(r.data['turns_since_trust_decay_check'], 0);
      expect(r.data['turns_since_trust_change'], 0);
      expect(r.data['trust_cap_level'], 0);
      expect(r.data['trust_breach_level'], 0);
      expect(r.data['trust_cap_hostility'], 0);
      expect(r.data['turns_since_trust_breach'], 999);
    }

    // An edited value survives reopen because the schema is already current.
    await db.customStatement("UPDATE sessions SET long_term_trust_score = 700 WHERE id = 'chat-0'");
    await db.close();

    db = AppDatabase.forReunification(File(work));
    expect((await _readTrustRows(db))['chat-0'], 700, reason: 'reopen keeps the edited long-term value');

    // Downgrade-style reset to v75 and reopen: ALTERs fail inside try/catch,
    // ltAdded stays false, so the seed UPDATE is skipped and 700 survives.
    await db.customStatement('PRAGMA user_version = 75');
    await db.close();

    db = AppDatabase.forReunification(File(work));
    expect(await _userVersion(db), db.schemaVersion, reason: 're-upgrade reaches the current schema again');
    expect((await _readTrustRows(db))['chat-0'], 700, reason: 'migration run twice does not reseed');

    await db.close();
    dir.deleteSync(recursive: true);
  });

  test('the migration body is idempotent when run twice against the same file', () async {
    final dir = Directory.systemTemp.createTempSync('fpai_v76_idem_');
    final work = '${dir.path}/library.db';
    await _writeV75Fixture(work);

    final first = AppDatabase.forReunification(File(work));
    expect(await _userVersion(first), first.schemaVersion);
    await first.close();

    // Force the ladder to run again from 75 on an already-migrated file.
    await _resetUserVersion(work, 75);

    final second = AppDatabase.forReunification(File(work));
    expect(await _userVersion(second), second.schemaVersion);
    final seeds = await _readTrustRows(second);
    for (var i = 0; i < _trustValues.length; i++) {
      expect(seeds['chat-$i'], _expectedSeeds[i], reason: 'second pass reseeds nothing and errors nowhere');
    }
    await second.close();
    dir.deleteSync(recursive: true);
  });
}
