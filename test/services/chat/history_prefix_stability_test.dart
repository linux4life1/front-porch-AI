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
import 'dart:math';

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
      return Directory.systemTemp.createTempSync('fpai_prefix_').path;
    }
    return null;
  });
}

class _ScriptedLlm extends LLMService {
  final List<String> chatPrompts = [];

  @override
  Stream<String> generateStream(GenerationParams params) async* {
    if (params.systemPrompt != null) {
      chatPrompts.add(params.prompt);
      yield '*She rocks slowly and hums about the porch, the garden, and '
          'the way the evening light moves through the screen door.*';
      return;
    }
    yield '';
  }

  @override
  bool get isReady => true;

  @override
  String get backendName => 'ScriptedLlm';
}

int _commonPrefix(String a, String b) {
  final n = min(a.length, b.length);
  var i = 0;
  while (i < n && a.codeUnitAt(i) == b.codeUnitAt(i)) {
    i++;
  }
  return i;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _setupPathProviderMock();

  late AppDatabase db;
  late StorageService storage;
  late ChatService chat;
  late _ScriptedLlm llm;

  setUp(() async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({
      'update_auto_check': false,
      'realism_default': false,
      'context_size': 3072,
    });
    db = AppDatabase.forTesting();
    storage = StorageService();
    llm = _ScriptedLlm();
    chat = ChatService(KoboldService(storage), UserPersonaService(db), storage, WorldRepository(storage, db))
      ..setDatabase(db)
      ..setCharacterRepository(CharacterRepository(db, storage))
      ..testLlmServiceOverride = llm;
    await storage.initialized;
  });

  tearDown(() => disposeChatThenCloseDb(chat, db));

  test('consecutive prompts keep the transcript prefix — even when the '
      'fixed blocks wobble in both directions', () async {
    final card = CharacterCard(
      name: 'Nia',
      description: 'Exists only inside the prefix-stability test.',
      firstMessage: 'The porch light hums in the dusk.',
    )..dbId = 'char-prefix-1';
    await chat.setActiveCharacter(card);

    const filler =
        'The porch boards creak under the runners as the light moves '
        'through the screen door, unhurried and warm, while the cicadas '
        'start all at once as if someone threw a switch down the street. ';
    await db.insertSession(SessionsCompanion.insert(id: 'sess-prefix', characterId: const Value('char-prefix-1')));
    for (var i = 0; i < 30; i++) {
      await db.insertMessage(
        MessagesCompanion.insert(
          id: 'seed-$i',
          sessionId: 'sess-prefix',
          position: i,
          sender: i.isOdd ? 'You' : 'Nia',
          isUser: i.isOdd,
          swipes: Value('["${filler * 3}(turn $i)"]'),
        ),
      );
    }
    await chat.loadSession('sess-prefix');
    chat.sessionGenSettings = ChatGenerationSettings()..maxLength = 400;

    await chat.sendMessage('Tell me about the evening.');
    chat.sessionGenSettings = ChatGenerationSettings()..maxLength = 1000;
    await chat.sendMessage('And the garden?');
    chat.sessionGenSettings = ChatGenerationSettings()..maxLength = 400;
    await chat.sendMessage('And the neighbours?');
    await chat.sendMessage('Stay a while longer?');

    expect(llm.chatPrompts, hasLength(4));
    for (var i = 2; i < llm.chatPrompts.length; i++) {
      final prev = llm.chatPrompts[i - 1];
      final next = llm.chatPrompts[i];
      final shared = _commonPrefix(prev, next);
      expect(
        shared,
        greaterThan(prev.length * 6 ~/ 10),
        reason:
            'turn ${i + 1}\'s prompt must extend turn $i\'s transcript, '
            'not rewrite it (shared $shared of ${prev.length} chars) — '
            'a collapsed prefix is the 2.8%-cache-efficiency bug',
      );
    }
  });
}
