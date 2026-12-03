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

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import '../../helpers/chat_db_teardown.dart';

void _setupPathProviderMock() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
    MethodCall call,
  ) async {
    if (call.method == 'getApplicationDocumentsDirectory') {
      return Directory.systemTemp.createTempSync('fpai_freshpersona_').path;
    }
    return null;
  });
}

class _InertLlm extends LLMService {
  @override
  Stream<String> generateStream(GenerationParams params) async* {
    yield '';
  }

  @override
  bool get isReady => true;

  @override
  String get backendName => 'InertLlm';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _setupPathProviderMock();

  late AppDatabase db;
  late StorageService storage;
  late CharacterRepository repo;
  late UserPersonaService personas;
  late ChatService chat;
  late String porchy;
  late String nightowl;

  setUp(() async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({'update_auto_check': false, 'realism_default': false});
    db = AppDatabase.forTesting();
    storage = StorageService();
    repo = CharacterRepository(db, storage);
    personas = UserPersonaService(db);
    chat = ChatService(KoboldService(storage), personas, storage, WorldRepository(storage, db))
      ..setDatabase(db)
      ..setCharacterRepository(repo)
      ..testLlmServiceOverride = _InertLlm();
    await storage.initialized;

    await personas.createPersona('', 'Porchy', 'Sits on the steps.', null);
    porchy = personas.persona.id;
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await personas.createPersona('', 'Nightowl', 'Up too late.', null);
    nightowl = personas.persona.id;
    expect(nightowl, isNot(porchy));
    await personas.setDefaultPersona(porchy);
    await personas.setActivePersona(porchy);
  });

  tearDown(() => disposeChatThenCloseDb(chat, db));

  Future<CharacterCard> seed(String name) async {
    final card = CharacterCard(
      name: name,
      description: 'Persona-default (#328) test card.',
      firstMessage: 'Evening, {{user}}. Pull up a chair.',
      frontPorchExtensions: FrontPorchExtensions(
        realismEnabled: false,
        needsSimEnabled: false,
        chaosModeEnabled: false,
      ),
    );
    await repo.addCharacter(card);
    return card;
  }

  Future<String> chatThenSwitchToNightowl(CharacterCard card) async {
    await chat.setActiveCharacter(card);
    await chat.sendMessage('Still me, still here.');
    final id = chat.currentSessionId!;
    await personas.setActivePersona(nightowl);
    await chat.persistSessionPersona();
    expect((await db.getSessionById(id))!.userPersonaId, nightowl);
    expect(personas.persona.id, nightowl);
    expect(personas.defaultPersonaId, porchy);
    return id;
  }

  Future<void> seedGroup(String id) async {
    await db.insertGroup(GroupsCompanion.insert(id: id, name: 'The Porch'));
    await db.insertGroupMember(
      GroupMembersCompanion.insert(
        id: '$id-mem',
        groupId: id,
        name: 'Evelyn',
        firstMessage: const Value('Evening, {{user}}. The screen door bangs.'),
        avatarFilename: Value('$id-mem.png'),
      ),
    );
  }

  Future<void> enterGroup(String id) => chat.setActiveGroup(
    GroupChat(id: id, name: 'The Porch'),
    groupRepo: GroupChatRepository(storage, db),
  );

  test('left-clicking a NEVER-opened character starts as the default persona, '
      'not the previous chat\'s in-chat persona', () async {
    final first = await seed('Porch Sitter');
    final second = await seed('Late Riser');
    final firstSessionId = await chatThenSwitchToNightowl(first);

    await chat.setActiveCharacter(second);

    final freshId = chat.currentSessionId;
    expect(freshId, isNotNull);
    expect(freshId, isNot(firstSessionId));
    expect(
      personas.persona.id,
      porchy,
      reason:
          'THE BUG (#328): the no-session path never reset the persona, so '
          'Nightowl from the previous chat leaked into the new one',
    );
    expect(
      (await db.getSessionById(freshId!))!.userPersonaId,
      porchy,
      reason: 'the greeting save must bind the new chat to the default',
    );
    expect(
      chat.messages.first.text,
      contains('Porchy'),
      reason: 'the greeting {{user}} must resolve as the default too',
    );
    expect(personas.defaultPersonaId, porchy);

    await chat.setActiveCharacter(first);
    expect(personas.persona.id, nightowl);
    expect((await db.getSessionById(firstSessionId))!.userPersonaId, nightowl);
  });

  test('a stored ZERO-message chat keeps its own persona (the '
      '_currentSessionId == null guard)', () async {
    final first = await seed('Porch Sitter');
    final second = await seed('Late Riser');
    const storedId = '1000';
    final now = DateTime.now();
    await db.insertSession(
      SessionsCompanion.insert(
        id: storedId,
        characterId: Value(second.dbId),
        userPersonaId: Value(nightowl),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    await chat.setActiveCharacter(first);
    await chat.sendMessage('hello');
    expect(personas.persona.id, porchy);

    await chat.setActiveCharacter(second);

    expect(personas.persona.id, nightowl, reason: 'an existing zero-message chat keeps the persona it was bound to');
    expect((await db.getSessionById(storedId))!.userPersonaId, nightowl);
    expect(
      (await db.getSessionById(chat.currentSessionId!))!.userPersonaId,
      nightowl,
      reason: 'and the greeting save carries that persona, not the default',
    );
  });

  test('entering a NEVER-opened group starts as the default persona, not the '
      'previous chat\'s in-chat persona', () async {
    final first = await seed('Porch Sitter');
    final firstSessionId = await chatThenSwitchToNightowl(first);
    await seedGroup('grp-fresh');

    await enterGroup('grp-fresh');

    final freshId = chat.currentSessionId;
    expect(chat.groupCharacters, hasLength(1));
    expect(freshId, isNotNull);
    expect(freshId, isNot(firstSessionId));
    expect(personas.persona.id, porchy, reason: 'group twin of #328: Nightowl must not leak into a new group');
    final row = (await db.getSessionById(freshId!))!;
    expect(row.groupId, 'grp-fresh');
    expect(row.userPersonaId, porchy);
    expect(chat.messages.first.text, contains('Porchy'));
    expect(personas.defaultPersonaId, porchy);
    expect((await db.getSessionById(firstSessionId))!.userPersonaId, nightowl);
  });

  test('re-entering a group restores ITS persona, not the default', () async {
    await seedGroup('grp-kept');
    await enterGroup('grp-kept');
    final groupSessionId = chat.currentSessionId!;
    await personas.setActivePersona(nightowl);
    await chat.persistSessionPersona();

    final first = await seed('Porch Sitter');
    await chat.setActiveCharacter(first);
    expect(personas.persona.id, porchy);

    await enterGroup('grp-kept');
    expect(chat.currentSessionId, groupSessionId);
    expect(personas.persona.id, nightowl, reason: 'the reset is for brand-new groups only');
  });
}
