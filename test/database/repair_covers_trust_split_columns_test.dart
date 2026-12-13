// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The schema-repair pass (ensureSchemaIsRepaired / _repairMissingSchemaColumns,
// the route AppDatabase.instance() runs on open) must add the eight v76 trust
// split columns to a sessions table that lacks them and seed long-term trust
// from trust_level once — only when this pass added the column.

import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/database/database.dart';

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

/// A file DB already at user_version 76 whose sessions table is missing the
/// eight v76 columns — the broken state repair exists for. Opening it runs no
/// migration (versions match); only repair can heal it.
Future<File> _writeUnhealedV76Fixture(String path) async {
  final file = File(path);
  if (file.existsSync()) file.deleteSync();
  final raw = NativeDatabase(file, enableMigrations: false);
  await raw.ensureOpen(_Open());
  await raw.runCustom('CREATE TABLE sessions (id TEXT NOT NULL PRIMARY KEY, trust_level INTEGER NOT NULL DEFAULT 0)');
  await raw.runCustom("INSERT INTO sessions (id, trust_level) VALUES ('chat-a', 85)");
  await raw.runCustom("INSERT INTO sessions (id, trust_level) VALUES ('chat-b', -250)");
  await raw.runCustom('PRAGMA user_version = 76');
  await raw.close();
  return file;
}

Future<List<String>> _sessionColumns(AppDatabase db) async {
  final cols = await db.customSelect('PRAGMA table_info(sessions)').get();
  return [for (final c in cols) c.data['name'] as String];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('repair adds the eight v76 columns and seeds long-term trust once', () async {
    final dir = Directory.systemTemp.createTempSync('fpai_v76_repair_');
    final work = await _writeUnhealedV76Fixture('${dir.path}/library.db');

    final db = AppDatabase.forReunification(work);
    // Precondition: the columns really are missing, so repair has work to do.
    expect(await _sessionColumns(db), isNot(contains('long_term_trust_score')));

    await db.ensureSchemaIsRepaired();

    final cols = await _sessionColumns(db);
    for (final c in _v76Columns) {
      expect(cols, contains(c), reason: 'sessions.$c healed by the repair pass');
    }

    final rows = await db.customSelect('SELECT id, long_term_trust_score FROM sessions').get();
    final seeds = {for (final r in rows) r.data['id'] as String: r.data['long_term_trust_score'] as int};
    expect(seeds['chat-a'], 85, reason: 'seeded from trust_level, clamped ±99');
    expect(seeds['chat-b'], -99, reason: 'trust -250 seeds at the -99 floor');

    // A second repair pass reseeds nothing: edited values survive.
    await db.customStatement("UPDATE sessions SET long_term_trust_score = 700 WHERE id = 'chat-a'");
    await db.ensureSchemaIsRepaired();
    final after = await db.customSelect("SELECT long_term_trust_score FROM sessions WHERE id = 'chat-a'").getSingle();
    expect(after.data['long_term_trust_score'], 700, reason: 'repair run twice does not reseed');

    await db.close();
    dir.deleteSync(recursive: true);
  });

  test('repair preserves an existing long-term score while healing missing counters', () async {
    final dir = await Directory.systemTemp.createTemp('fpai_v76_existing_score_');
    addTearDown(() => dir.delete(recursive: true));
    final work = await _writeUnhealedV76Fixture('${dir.path}/library.db');
    final raw = NativeDatabase(work, enableMigrations: false);
    try {
      await raw.ensureOpen(_Open());
      await raw.runCustom('ALTER TABLE sessions ADD COLUMN long_term_trust_score INTEGER NOT NULL DEFAULT 0');
      await raw.runCustom("UPDATE sessions SET long_term_trust_score = 700 WHERE id = 'chat-a'");
    } finally {
      await raw.close();
    }

    final db = AppDatabase.forReunification(work);
    addTearDown(db.close);
    expect(await _sessionColumns(db), isNot(contains('turns_since_trust_breach')));

    await db.ensureSchemaIsRepaired();

    final healed = await db.customSelect(
      "SELECT long_term_trust_score, turns_since_trust_breach FROM sessions WHERE id = 'chat-a'",
    ).getSingle();
    expect(healed.data['long_term_trust_score'], 700);
    expect(healed.data['turns_since_trust_breach'], 999);
  });
}
