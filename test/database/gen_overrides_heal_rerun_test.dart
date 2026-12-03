// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/database/database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late File dbFile;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('fpai_v39_rerun_');
    dbFile = File('${dir.path}/rollback.db');
  });

  tearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } catch (_) { /* no-op */ }
  });

  Future<String?> genSettingsOf(AppDatabase db, String id) async {
    final row = await db
        .customSelect('SELECT generation_settings AS g FROM sessions WHERE id = ?', variables: [Variable(id)])
        .getSingle();
    return row.data['g'] as String?;
  }

  test('a rollback and re-upgrade keeps per-chat sampler overrides', () async {
    var db = AppDatabase.forReunification(dbFile);
    await db.insertSession(SessionsCompanion.insert(id: 'chat-1'));
    await db.customUpdate(
      'UPDATE sessions SET generation_settings = ? WHERE id = ?',
      variables: [Variable('{"temperature":0.62,"repeat_penalty":1.08}'), Variable('chat-1')],
    );
    expect(await genSettingsOf(db, 'chat-1'), contains('temperature'));

    await db.customStatement('PRAGMA user_version = 38');
    await db.close();

    db = AppDatabase.forReunification(dbFile);
    final after = await genSettingsOf(db, 'chat-1');
    await db.close();

    expect(after, contains('temperature'), reason: 'the v39 heal must not re-run on a database already past v39');
    expect(after, contains('repeat_penalty'));
  });
}
