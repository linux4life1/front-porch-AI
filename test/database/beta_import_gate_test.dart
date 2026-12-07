// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/database/database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  setUp(() => db = AppDatabase.forTesting());
  tearDown(() async => db.close());

  test('a freshly created database reports no user content', () async {
    expect(await db.hasNoUserContent(), isTrue);
  });

  test('one character is enough to withdraw the offer', () async {
    await db.insertCharacter(CharactersCompanion(name: const Value('Nina')));
    expect(await db.hasNoUserContent(), isFalse);
  });

  test('a chat with no characters still counts as content', () async {
    await db.insertSession(SessionsCompanion.insert(id: 's-1'));
    expect(await db.hasNoUserContent(), isFalse);
  });

  test('a group counts as content', () async {
    await db.insertGroup(GroupsCompanion.insert(id: 'g-1', name: 'The Porch'));
    expect(await db.hasNoUserContent(), isFalse);
  });

  test('the default persona a fresh install seeds is not content', () async {
    await db.insertPersona(PersonasCompanion.insert(id: 'p-1', name: const Value('User')));
    expect(await db.hasNoUserContent(), isTrue);
  });
}
