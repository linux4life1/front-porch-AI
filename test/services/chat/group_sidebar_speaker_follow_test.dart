// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

// The group sidebar follows the speaker, not whichever member happens to sit
// first in the cast. A tapped chip is a pin until the next turn. Proven red:
// restore `return cast.first;` in `focusedChatParticipant` and the "follows
// the reply" case shows Zinna after Senjumaru answered.

import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/pages/chat_page.speakers.dart';

import '../../../integration_test/support/fake_backend.dart';
import '../../helpers/chat_service_harness.dart';

void _setupPathProviderMock() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (MethodCall call) async {
    if (call.method == 'getApplicationDocumentsDirectory') {
      return Directory.systemTemp.createTempSync('fpai_follow_').path;
    }
    return null;
  });
}

const _off = '{"realism_engine":{"realism_enabled":false}}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _setupPathProviderMock();

  late AppDatabase db;
  late StorageService storage;
  late ChatService chat;
  late FakeBackendServer backend;

  setUp(() async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({
      'update_auto_check': false,
      'realism_default': false,
    });
    // Chat chunks are paced so the handler can catch the speaking turn.
    backend = await FakeBackendServer.start(
      replyPieces: const ['The loom ', 'clicks ', 'once.'],
      chatChunkDelay: const Duration(milliseconds: 150),
    );
    db = AppDatabase.forTesting();
    storage = StorageService();
    chat = buildTestChatService(
      db,
      storage,
      repository: CharacterRepository(db, storage),
      llm: OpenRouterService(
        apiUrl: '${backend.baseUrl}/v1',
        modelName: 'smoke-model',
      ),
    );
    await storage.initialized;
  });

  tearDown(() async {
    chat.dispose();
    await backend.close();
    await db.close();
  });

  Future<void> bootGroup() async {
    await db.insertGroup(
      GroupsCompanion.insert(id: 'grp-follow', name: 'The Cast'),
    );
    await db.insertGroupMember(
      GroupMembersCompanion.insert(
        id: 'mem-zinna',
        groupId: 'grp-follow',
        name: 'Zinna',
        avatarFilename: const Value('zinna.png'),
        frontPorchExtensions: const Value(_off),
      ),
    );
    await db.insertGroupMember(
      GroupMembersCompanion.insert(
        id: 'mem-senju',
        groupId: 'grp-follow',
        name: 'Senjumaru',
        avatarFilename: const Value('senju.png'),
        frontPorchExtensions: const Value(_off),
      ),
    );
    await chat.setActiveGroup(
      GroupChat(id: 'grp-follow', name: 'The Cast'),
      groupRepo: GroupChatRepository(storage, db),
    );
  }

  CharacterCard member(String name) => chat.groupCharacters.firstWhere((c) => c.name == name);

  test('the sidebar follows the member whose reply landed last', () async {
    await bootGroup();
    expect(chat.activeSpeaker?.name, 'Zinna', reason: 'nothing spoken yet');

    chat.setNextCharacter(member('Senjumaru'));
    await chat.sendMessage('What do you see?');

    expect(chat.messages.last.sender, 'Senjumaru');
    expect(focusedChatParticipant(chat, null)?.name, 'Senjumaru');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('a tapped member stays until the next turn starts', () async {
    await bootGroup();
    chat.setNextCharacter(member('Senjumaru'));
    await chat.sendMessage('What do you see?');

    expect(chat.activeSpeaker?.name, 'Senjumaru');
    final zinna = chat.cast.firstWhere((p) => p.name == 'Zinna');
    expect(focusedChatParticipant(chat, zinna.id)?.name, 'Zinna');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
    'the sidebar shows the speaker while their turn is still running',
    () async {
      await bootGroup();
      chat.setNextCharacter(member('Senjumaru'));

      final send = chat.sendMessage('What do you see?');
      ChatParticipant? duringTurn;
      for (var i = 0; i < 200 && duringTurn == null; i++) {
        if (chat.turnSpeaker != null) duringTurn = chat.activeSpeaker;
        if (duringTurn == null) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      }
      expect(duringTurn?.name, 'Senjumaru');
      expect(focusedChatParticipant(chat, null)?.name, 'Senjumaru');

      await send;
      expect(chat.turnSpeaker, isNull);
      expect(focusedChatParticipant(chat, null)?.name, 'Senjumaru');
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
