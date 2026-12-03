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

import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart' show Pockets;
import 'package:front_porch_ai/services/character_repository.dart';
import 'package:front_porch_ai/services/group_chat_repository.dart';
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
    chat = ChatService(KoboldService(storage), personas, storage, worlds)
      ..setDatabase(db)
      ..setCharacterRepository(CharacterRepository(db, storage));

    await storage.initialized;

    await storage.realismSettings.setPocketsEnabled(true);
  });

  tearDown(() => disposeChatThenCloseDb(chat, db));

  CharacterCard dressed(String name, String id) => CharacterCard(
    name: name,
    firstMessage: 'Evening.',
    frontPorchExtensions: FrontPorchExtensions(
      inventory: Pockets.cardJsonFrom(worn: const ['flour-dusted apron (well-worn)'], carrying: const ['shop keys']),
    ),
  )..dbId = id;

  Pockets? sidebarSees() {
    final c = chat.activeCharacter;
    if (c == null) return null;
    return chat.pocketsFor(chat.characterIdFor(c));
  }

  void expectDressed(Pockets? p, {required String reason}) {
    expect(p, isNotNull, reason: reason);
    expect(p!.worn.map((i) => i.name), contains('flour-dusted apron'), reason: reason);
    expect(p.carrying.map((i) => i.name), contains('shop keys'), reason: reason);
  }

  test('opening a chat with a dressed character shows her wardrobe at once', () async {
    await chat.setActiveCharacter(dressed('Jennifer', 'char-open'));

    expectDressed(
      sidebarSees(),
      reason:
          'THE REPORTED BUG. Nothing has been typed yet — this is message '
          '0, the greeting. seedPocketsFromCards ran only from sendMessage and '
          'session restore, so the record was null and the sidebar drew '
          'nothing until after the first reply',
    );
  });

  test('and again after New Chat, which is where an author actually looks', () async {
    final card = dressed('Jennifer', 'char-new');
    await chat.setActiveCharacter(card);
    await chat.startNewChat();

    expectDressed(
      sidebarSees(),
      reason:
          'startNewChat nulls the record in its own reset block and did '
          'not re-seed; its comment claimed the first pass would',
    );
  });

  test('an undressed character still gets no record, not an empty one', () async {
    await chat.setActiveCharacter(CharacterCard(name: 'Plain', firstMessage: 'Hi.')..dbId = 'char-plain');

    expect(sidebarSees(), isNull);
  });

  test('with the switch off, opening a dressed character shows nothing', () async {
    await storage.realismSettings.setPocketsEnabled(false);
    await chat.setActiveCharacter(dressed('Jennifer', 'char-off'));

    expect(sidebarSees(), isNull);
  });

  test('turning the switch off hides a record that already exists', () async {
    await chat.setActiveCharacter(dressed('Jennifer', 'char-hide'));
    expectDressed(sidebarSees(), reason: 'need a live record before the switch goes down');

    await storage.realismSettings.setPocketsEnabled(false);
    expect(
      chat.pocketsFor(chat.characterIdFor(chat.activeCharacter!)),
      isNull,
      reason:
          'pocketsFor must hide when the switch is down — the seed already '
          'ran, so a missing gate would still return the apron and keys',
    );
  });

  test('a group member arrives dressed too — parity, and a different trap', () async {
    await db.insertGroup(GroupsCompanion.insert(id: 'grp-1', name: 'The Bakery'));
    await db.insertGroupMember(
      GroupMembersCompanion.insert(
        id: 'mem-1',
        groupId: 'grp-1',
        name: 'Jennifer',
        frontPorchExtensions: Value(
          jsonEncode({
            'realism_engine': {
              'inventory': Pockets.cardJsonFrom(
                worn: const ['flour-dusted apron (well-worn)'],
                carrying: const ['shop keys'],
              ),
            },
          }),
        ),
      ),
    );

    await chat.setActiveGroup(
      GroupChat(id: 'grp-1', name: 'The Bakery'),
      groupRepo: GroupChatRepository(storage, db),
    );

    final member = chat.groupCharacters.firstWhere((c) => c.name == 'Jennifer');
    expectDressed(
      chat.pocketsFor(chat.characterIdFor(member)),
      reason:
          'entering a group must dress its members exactly as entering a '
          '1:1 dresses her — the group prompt reads the same record',
    );

    await chat.startNewChat();
    final after = chat.groupCharacters.firstWhere((c) => c.name == 'Jennifer');
    expectDressed(
      chat.pocketsFor(chat.characterIdFor(after)),
      reason:
          'startNewChat in a group — the branch whose _groupRealism rebuild '
          'would have eaten a seed placed beside the null',
    );
  });

  test('a group New Chat re-reads the Porch Life Chaos default', () async {
    await db.insertGroup(GroupsCompanion.insert(id: 'grp-chaos', name: 'The Bakery'));
    await db.insertGroupMember(GroupMembersCompanion.insert(id: 'mem-c', groupId: 'grp-chaos', name: 'Jennifer'));

    await chat.setActiveGroup(
      GroupChat(id: 'grp-chaos', name: 'The Bakery'),
      groupRepo: GroupChatRepository(storage, db),
    );
    expect(chat.chaosModeService.chaosModeEnabled, isFalse);

    await storage.realismSettings.setChaosModeDefault(true);
    await chat.startNewChat();

    expect(
      chat.chaosModeService.chaosModeEnabled,
      isTrue,
      reason:
          'the group branch never re-read the global, so a fresh group chat '
          'started with Chaos off however the user had set it',
    );
  });

  test('a chat that has moved on is not re-dressed from the card', () async {
    final card = dressed('Jennifer', 'char-moved');
    await chat.setActiveCharacter(card);
    final id = chat.characterIdFor(chat.activeCharacter!);

    chat.setPocketsFor(id, Pockets.fromJson(Pockets.cardJsonFrom(worn: const ['apron (muddy)'], carrying: const [])));

    chat.seedPocketsFromCards();

    final p = chat.pocketsFor(id);
    expect(p!.carrying, isEmpty, reason: 'the keys were put down and stay down');
    expect(p.worn.single.name, 'apron');
  });
}
