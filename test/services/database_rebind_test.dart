// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Front Porch AI is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/embedding_service.dart';
import 'package:front_porch_ai/services/memory_service.dart';
import 'package:front_porch_ai/services/services.dart';

void _setupPathProviderMock(String docsDir) {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
    MethodCall call,
  ) async {
    if (call.method == 'getApplicationDocumentsDirectory') return docsDir;
    return null;
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory docsDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    docsDir = Directory.systemTemp.createTempSync('fpai_rebind_');
    _setupPathProviderMock(docsDir.path);
    await AppDatabase.closeAndReset();
  });

  tearDown(() async {
    await AppDatabase.closeAndReset();
    try {
      docsDir.deleteSync(recursive: true);
    } catch (_) { /* no-op */ }
  });

  group('AppDatabase singleton lifecycle', () {
    test('current tracks the open instance and is null once reset', () async {
      expect(AppDatabase.current, isNull, reason: 'nothing is open before instance() is called');

      final db = await AppDatabase.instance();
      expect(AppDatabase.current, same(db));

      await AppDatabase.closeAndReset();
      expect(AppDatabase.current, isNull);
    });

    test('close() alone leaves the singleton in place — closeAndReset is what '
        'lets instance() hand back a NEW database', () async {
      final first = await AppDatabase.instance();

      await first.close();
      expect(await AppDatabase.instance(), same(first), reason: 'close() must not be mistaken for a reset');

      await AppDatabase.closeAndReset();
      final second = await AppDatabase.instance();
      expect(second, isNot(same(first)), reason: 'only closeAndReset gives a genuinely reopened database');
    });
  });

  group('ChatService database rebind', () {
    late StorageService storage;
    late AppDatabase oldDb;
    late AppDatabase newDb;
    late MemoryService memory;
    late ChatService chat;

    setUp(() {
      storage = StorageService();
      oldDb = AppDatabase.forTesting(sameIsolate: true);
      newDb = AppDatabase.forTesting(sameIsolate: true);
      memory = MemoryService(EmbeddingService(storage), storage, oldDb);
      chat = ChatService(KoboldService(storage), UserPersonaService(oldDb), storage, WorldRepository(storage, oldDb))
        ..setDatabase(oldDb);
      chat.setMemoryService(memory);
    });

    tearDown(() async {
      chat.dispose();
      await oldDb.close();
      await newDb.close();
    });

    test('updateDatabase carries the owned MemoryService across the swap', () async {
      chat.updateDatabase(newDb);
      await oldDb.close();

      await expectLater(memory.getAllContentForCharacters(const ['Aerin_1782587668376']), completion(isEmpty));
    });

    test('setDatabase is a true alias, so startup wiring cannot drift', () async {
      chat.setDatabase(newDb);
      await oldDb.close();

      await expectLater(
        memory.getAllContentForCharacters(const ['Aerin_1782587668376']),
        completion(isEmpty),
        reason: 'setDatabase must rebind exactly what updateDatabase rebinds',
      );
    });
  });

  group('liveDatabase', () {
    testWidgets('falls back to the provided database when nothing is open', (tester) async {
      final provided = AppDatabase.forTesting(sameIsolate: true);
      addTearDown(() async => provided.close());

      late AppDatabase resolved;
      await tester.pumpWidget(
        Provider<AppDatabase>.value(
          value: provided,
          child: Builder(
            builder: (context) {
              resolved = liveDatabase(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(resolved, same(provided), reason: 'widget tests pump a provider without ever opening a singleton');
    });

    testWidgets('prefers the live singleton over a stale provided snapshot', (tester) async {
      final stale = AppDatabase.forTesting(sameIsolate: true);
      addTearDown(() async => stale.close());
      late final AppDatabase live;
      await tester.runAsync(() async => live = await AppDatabase.instance());

      late AppDatabase resolved;
      await tester.pumpWidget(
        Provider<AppDatabase>.value(
          value: stale,
          child: Builder(
            builder: (context) {
              resolved = liveDatabase(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(resolved, same(live));
      expect(resolved, isNot(same(stale)));
    });
  });
}
