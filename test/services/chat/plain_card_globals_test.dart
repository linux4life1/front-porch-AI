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

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat_service.dart';
import 'package:front_porch_ai/services/kobold_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';
import 'package:front_porch_ai/services/world_repository.dart';
import '../../helpers/chat_db_teardown.dart';

void _setupPathProviderMock() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
    MethodCall call,
  ) async {
    if (call.method == 'getApplicationDocumentsDirectory') {
      return Directory.systemTemp.createTempSync('fpai_docs_').path;
    }
    return null;
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _setupPathProviderMock();

  late AppDatabase db;
  late StorageService storage;
  late ChatService chat;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting();
    storage = StorageService();
    final personas = UserPersonaService(db);
    final worlds = WorldRepository(storage, db);
    chat = ChatService(KoboldService(storage), personas, storage, worlds)..setDatabase(db);
    await storage.initialized;
  });

  tearDown(() => disposeChatThenCloseDb(chat, db));

  CharacterCard plain(String id) => CharacterCard(name: 'Imported', firstMessage: 'Evening.')..dbId = id;

  test('the global Chaos default reaches a plain imported card', () async {
    await storage.realismSettings.setChaosModeDefault(true);

    await chat.setActiveCharacter(plain('plain-chaos'));

    expect(
      chat.chaosModeService.chaosModeEnabled,
      isTrue,
      reason:
          'the guard skipped every card with no extensions — which is '
          'every plain import, the exact population the OR-override exists for',
    );
  });

  test('the global Realism default reaches one too', () async {
    await storage.realismSettings.setRealismDefault(true);

    await chat.setActiveCharacter(plain('plain-realism'));

    expect(chat.realismEnabled, isTrue);
  });

  test('a card that DOES carry extensions is unchanged', () async {
    await storage.realismSettings.setChaosModeDefault(false);

    await chat.setActiveCharacter(
      CharacterCard(
        name: 'Authored',
        firstMessage: 'Hi.',
        frontPorchExtensions: FrontPorchExtensions(chaosModeEnabled: true),
      )..dbId = 'authored',
    );

    expect(
      chat.chaosModeService.chaosModeEnabled,
      isTrue,
      reason:
          'the card asked for Chaos; the global being off must not veto it '
          '— this is an OR-override, not an AND-gate',
    );
  });

  test('globals off leave a plain card alone', () async {
    await chat.setActiveCharacter(plain('plain-off'));

    expect(chat.chaosModeService.chaosModeEnabled, isFalse);
    expect(chat.realismEnabled, isFalse);
  });

  test('the card itself is not given an extensions object', () async {
    final card = plain('plain-untouched');
    await chat.setActiveCharacter(card);

    expect(card.frontPorchExtensions, isNull);
  });
}
