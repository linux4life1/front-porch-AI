// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Home Chat History must not spawn a replacement chat when the deleted
// session is the open one and nothing remains. In-chat folder keeps the
// startNewChat last-session behaviour (startReplacement default true).

import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/services/chat_service.dart';
import 'package:front_porch_ai/services/kobold_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';
import 'package:front_porch_ai/services/world_repository.dart';
import '../../helpers/chat_db_teardown.dart';

void _setupPathProviderMock() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'getApplicationDocumentsDirectory') {
          return Directory.systemTemp.createTempSync('fpai_del_sess_').path;
        }
        return null;
      });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _setupPathProviderMock();

  late AppDatabase db;
  late ChatService chat;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting();
    final storage = StorageService();
    final personas = UserPersonaService(db);
    final worlds = WorldRepository(storage, db);
    chat = ChatService(KoboldService(storage), personas, storage, worlds)
      ..setDatabase(db);
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });

  tearDown(() => disposeChatThenCloseDb(chat, db));

  Future<CharacterCard> seedOnlySession() async {
    await db.insertCharacter(
      CharactersCompanion.insert(
        id: 'char-a',
        name: 'Misty',
        imagePath: const Value('/tmp/Misty_1.png'),
      ),
    );
    await db.insertSession(
      SessionsCompanion.insert(
        id: 'sess-only',
        characterId: const Value('char-a'),
        name: const Value('The last chat'),
      ),
    );
    await db.insertMessage(
      MessagesCompanion.insert(
        id: 'm0',
        sessionId: 'sess-only',
        position: 0,
        sender: 'Misty',
        isUser: false,
        swipes: const Value('["Evening."]'),
      ),
    );
    final card = CharacterCard(name: 'Misty', imagePath: '/tmp/Misty_1.png')
      ..dbId = 'char-a';
    await chat.setActiveCharacter(card);
    await chat.loadSession('sess-only');
    expect(chat.currentSessionId, 'sess-only');
    return card;
  }

  test('Home delete of the last chat does not spawn a replacement', () async {
    await seedOnlySession();

    await chat.deleteSession('sess-only', startReplacement: false);

    expect(chat.currentSessionId, isNull);
    expect(await db.getSessionsForCharacter('char-a'), isEmpty);
  });

  test('in-chat delete of the last chat still starts a replacement', () async {
    await seedOnlySession();

    await chat.deleteSession('sess-only');

    expect(chat.currentSessionId, isNotNull);
    expect(chat.currentSessionId, isNot('sess-only'));
  });
  Future<void> anotherSession(String id) async {
    await db.insertSession(
      SessionsCompanion.insert(
        id: id,
        characterId: const Value('char-a'),
        name: Value(id),
        createdAt: Value(DateTime(2026, 1, 1)),
      ),
    );
    await db.insertMessage(
      MessagesCompanion.insert(
        id: '$id-message',
        sessionId: id,
        position: 0,
        sender: 'Misty',
        isUser: false,
        swipes: const Value('["Kept conversation."]'),
      ),
    );
  }

  test('deleting the active session loads the survivor without resurrecting the deleted row', () async {
    await seedOnlySession();
    await anotherSession('survivor');
    await chat.deleteSession('sess-only');
    await chat.flushPendingSaves();

    expect(chat.currentSessionId, 'survivor');
    expect(await db.getSessionById('sess-only'), isNull);
    expect(await db.getMessagesForSession('sess-only'), isEmpty);
    expect(await db.getMessagesForSession('survivor'), hasLength(1));
    expect((await db.getSessionsForCharacter('char-a')).map((s) => s.id), [
      'survivor',
    ]);
  });

  test(
    'bulk deleting active and inactive chats picks a survivor only once',
    () async {
      await seedOnlySession();
      await anotherSession('selected-too');
      await anotherSession('untouched');

      await chat.deleteSessions(['sess-only', 'selected-too', 'selected-too']);
      await chat.flushPendingSaves();

      expect(chat.currentSessionId, 'untouched');
      expect(await db.getSessionById('sess-only'), isNull);
      expect(await db.getSessionById('selected-too'), isNull);
      expect(await db.getMessagesForSession('sess-only'), isEmpty);
      expect(await db.getMessagesForSession('selected-too'), isEmpty);
      expect((await db.getSessionsForCharacter('char-a')).map((s) => s.id), [
        'untouched',
      ]);
    },
  );

  test('history shows the last recorded model from the selected swipe, not the live backend', () async {
    await seedOnlySession();
    await anotherSession('legacy');
    await db.insertMessage(
      MessagesCompanion.insert(
        id: 'recorded-reply',
        sessionId: 'sess-only',
        position: 1,
        sender: 'Misty',
        isUser: false,
        swipes: const Value('["a","b"]'),
        swipeIndex: const Value(1),
        swipeMetadata: const Value(
          '[{"generation":{"model_name":"Other"}},{"generation":{"model_name":"Recorded Model"}}]',
        ),
      ),
    );
    await db.insertMessage(
      MessagesCompanion.insert(
        id: 'newer-user',
        sessionId: 'sess-only',
        position: 2,
        sender: 'User',
        isUser: true,
        swipes: const Value('["Hello"]'),
        metadata: const Value('{"generation":{"model_name":"Not a reply"}}'),
      ),
    );
    final summaries = await chat.getSessionsForId('Misty_1');
    final saved = summaries.singleWhere((s) => s['id'] == 'sess-only');
    expect(saved['last_model'], 'Recorded Model');
    expect(saved['is_current'], isTrue);
    expect(
      summaries.singleWhere((s) => s['id'] == 'legacy')['last_model'],
      isNull,
    );
  });

  test('queued saves cannot recreate a deleted active conversation', () async {
    await seedOnlySession();
    await anotherSession('survivor');
    final savedBefore = await db.getMessagesForSession('survivor');

    // These saves are queued synchronously, but their writes run later. Start
    // deletion before awaiting either one, as an in-flight UI edit can do.
    final queuedA = chat.flushPendingSaves();
    final queuedB = chat.flushPendingSaves();
    final deleting = chat.deleteSession('sess-only');
    await Future.wait([queuedA, queuedB, deleting]);
    await chat.flushPendingSaves();

    expect(chat.currentSessionId, 'survivor');
    expect(await db.getSessionById('sess-only'), isNull);
    expect(await db.getMessagesForSession('sess-only'), isEmpty);
    expect((await db.getMessagesForSession('survivor')).map((m) => m.swipes),
        savedBefore.map((m) => m.swipes));
    expect((await db.getSessionsForCharacter('char-a')).map((s) => s.id),
        ['survivor']);
  });


  test('same-second imported histories use insertion order for replacement', () async {
    await seedOnlySession();
    await anotherSession('z-inserted-first');
    await anotherSession('a-inserted-last');

    final list = await chat.getSessions();
    expect(list.map((s) => s['id']), ['sess-only', 'a-inserted-last', 'z-inserted-first']);
    await chat.deleteSession('sess-only');
    expect(chat.currentSessionId, 'a-inserted-last');
    expect((await db.getMessagesForSession('z-inserted-first')).single.swipes,
        '["Kept conversation."]');
  });

}
