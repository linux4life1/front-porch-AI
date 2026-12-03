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

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chat/chat.dart' show DreamService;
import '../../helpers/chat_db_teardown.dart';

void _setupPathProviderMock() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
    MethodCall call,
  ) async {
    if (call.method == 'getApplicationDocumentsDirectory') {
      return Directory.systemTemp.createTempSync('fpai_dream_').path;
    }
    return null;
  });
}

const _dreamText =
    'I was back on the porch steps, but the boards kept stretching away from '
    'me. Someone was laughing softly behind the screen door.';

class _ScriptedLlm extends LLMService {
  _ScriptedLlm(this.chatReplies, this.timeVerdicts);

  final List<String> chatReplies;
  int _chatIndex = 0;

  final List<String> timeVerdicts;
  int _timeIndex = 0;

  final List<String> dreamPrompts = [];

  @override
  Stream<String> generateStream(GenerationParams params) async* {
    final p = params.prompt;

    if (params.systemPrompt != null) {
      final reply = chatReplies[_chatIndex < chatReplies.length ? _chatIndex : chatReplies.length - 1];
      _chatIndex++;
      yield reply;
      return;
    }

    if (p.contains('Write the dream')) {
      dreamPrompts.add(p);
      yield _dreamText;
      return;
    }
    if (p.contains('minutes_elapsed')) {
      final verdict = timeVerdicts[_timeIndex < timeVerdicts.length ? _timeIndex : timeVerdicts.length - 1];
      _timeIndex++;
      yield verdict;
      return;
    }
    if (p.contains('current physical position and stance')) {
      yield '{"posture": "none"}';
      return;
    }
    if (p.contains('relationship_delta')) {
      yield '{"relationship_delta":0,"trust_delta":0,'
          '"bond_reason":"steady","trust_reason":"steady"}';
      return;
    }
    if (p.contains('emotion_intensity')) {
      yield '{"emotion":"neutral","emotion_intensity":"mild"}';
      return;
    }
    if (p.contains('fixation_topic')) {
      yield '{"fixation_topic":"none","proposed_objective":"none"}';
      return;
    }
    yield '';
  }

  @override
  bool get isReady => true;

  @override
  String get backendName => 'ScriptedLlm';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _setupPathProviderMock();

  group('DreamService.parkPrefetch/takePrefetch', () {
    DreamService svc() => DreamService(fireEval: (_) async => null, isEnabled: () => true);

    test('take returns the parked dream for the matching session', () async {
      final s = svc();
      s.parkPrefetch(
        sessionId: 'a',
        ownerName: 'Nia',
        ownerId: 'nia-stable',
        ownerCharacterId: 'char-1',
        dream: Future.value('the dream'),
      );
      final taken = s.takePrefetch('a');
      expect(taken, isNotNull);
      expect(taken!.ownerName, 'Nia');
      expect(taken.ownerId, 'nia-stable');
      expect(taken.ownerCharacterId, 'char-1');
      expect(await taken.dream, 'the dream');
    });

    test('single-take: a second take returns null', () {
      final s = svc();
      s.parkPrefetch(
        sessionId: 'a',
        ownerName: 'Nia',
        ownerId: 'nia-stable',
        ownerCharacterId: null,
        dream: Future.value(null),
      );
      expect(s.takePrefetch('a'), isNotNull);
      expect(s.takePrefetch('a'), isNull);
    });

    test('session mismatch discards the park — a dream generated for one chat '
        'must never surface in another, not even later in the right one', () {
      final s = svc();
      s.parkPrefetch(
        sessionId: 'a',
        ownerName: 'Nia',
        ownerId: 'nia-stable',
        ownerCharacterId: null,
        dream: Future.value('the dream'),
      );
      expect(s.takePrefetch('b'), isNull);
      expect(s.takePrefetch('a'), isNull);
    });

    test('null session takes nothing and clears', () {
      final s = svc();
      s.parkPrefetch(
        sessionId: 'a',
        ownerName: 'Nia',
        ownerId: 'nia-stable',
        ownerCharacterId: null,
        dream: Future.value('the dream'),
      );
      expect(s.takePrefetch(null), isNull);
      expect(s.takePrefetch('a'), isNull);
    });

    test('take with nothing parked is null', () {
      expect(svc().takePrefetch('a'), isNull);
    });
  });

  group('dream prefetch wiring (real ChatService, scripted LLM)', () {
    late AppDatabase db;
    late StorageService storage;
    late ChatService chat;
    late _ScriptedLlm llm;

    Future<void> boot(List<String> replies, List<String> timeVerdicts) async {
      HttpOverrides.global = null;
      SharedPreferences.setMockInitialValues({'update_auto_check': false, 'realism_default': true});
      db = AppDatabase.forTesting();
      storage = StorageService();
      llm = _ScriptedLlm(replies, timeVerdicts);
      chat = ChatService(KoboldService(storage), UserPersonaService(db), storage, WorldRepository(storage, db))
        ..setDatabase(db)
        ..setCharacterRepository(CharacterRepository(db, storage))
        ..testLlmServiceOverride = llm;
      await storage.initialized;
    }

    tearDown(() => disposeChatThenCloseDb(chat, db));

    Future<void> drainUntil(bool Function() done) async {
      for (var i = 0; i < 200 && !done(); i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    test('a crossed night fires the dream call during THAT turn, and the next '
        'send inserts the finished dream before the morning message', () async {
      await boot(
        ['*She yawns, whispers goodnight, and falls asleep.*', '*She stretches in the pale light, remembering.*'],
        ['{"minutes_elapsed": 60, "new_day": true}', '{"minutes_elapsed": 5, "new_day": false}'],
      );
      final card = CharacterCard(
        name: 'Nia',
        description: 'Exists only inside the dream-prefetch test.',
        firstMessage: 'The porch light hums in the dusk.',
        frontPorchExtensions: FrontPorchExtensions(
          realismEnabled: true,
          needsSimEnabled: false,
          chaosModeEnabled: false,
        ),
      )..dbId = 'char-dream-1';
      await chat.setActiveCharacter(card);
      await chat.setStoryClock(DateTime.utc(2026, 3, 3, 18, 30));

      await chat.sendMessage('Goodnight — see you in the morning.');
      await drainUntil(() => llm.dreamPrompts.isNotEmpty);

      expect(
        llm.dreamPrompts,
        hasLength(1),
        reason:
            'THE DE-BLOCK. The dream call must fire from the turn whose '
            'clock crossed the night (post-generation prefetch), not from '
            'the next sendMessage — this assertion runs before any second '
            'send exists.',
      );
      expect(llm.dreamPrompts.single, contains('Write the dream Nia'));
      expect(
        chat.messages.any((m) => m.activeMetadata?['is_dream'] == true),
        isFalse,
        reason:
            'the dream is PARKED, not shown — it surfaces before the next '
            'morning message, exactly where the blocking design put it',
      );

      await chat.sendMessage('Good morning. Sleep well?');

      final msgs = chat.messages;
      final dreams = msgs.where((m) => m.activeMetadata?['is_dream'] == true).toList();
      expect(dreams, hasLength(1));
      expect(dreams.single.text, _dreamText);
      expect(dreams.single.sender, 'Nia');
      final dreamIdx = msgs.indexOf(dreams.single);
      final morningIdx = msgs.indexWhere((m) => m.isUser && m.text.startsWith('Good morning'));
      expect(
        dreamIdx,
        morningIdx - 1,
        reason:
            'insertion position unchanged from the blocking design: the '
            'dream sits immediately before the morning message that '
            'surfaced it',
      );
      expect(llm.dreamPrompts, hasLength(1), reason: 'the consumer inserts the parked text — it never re-fires');

      final rows = await db.select(db.journalMemories).get();
      final dreamCards = rows.where((r) {
        final md = r.metadata;
        if (md == null) return false;
        return (jsonDecode(md) as Map)['kind'] == 'dream';
      }).toList();
      expect(dreamCards, hasLength(1));
      expect(dreamCards.single.content, _dreamText);
    });

    test('an ordinary turn parks nothing and fires no dream call', () async {
      await boot(['*She waves from the steps.*'], ['{"minutes_elapsed": 5, "new_day": false}']);
      final card = CharacterCard(
        name: 'Nia',
        description: 'Exists only inside the dream-prefetch test.',
        firstMessage: 'The porch light hums in the dusk.',
        frontPorchExtensions: FrontPorchExtensions(
          realismEnabled: true,
          needsSimEnabled: false,
          chaosModeEnabled: false,
        ),
      )..dbId = 'char-dream-2';
      await chat.setActiveCharacter(card);
      await chat.setStoryClock(DateTime.utc(2026, 3, 3, 18, 30));

      await chat.sendMessage('Evening. Mind if I sit?');
      await drainUntil(() => llm.dreamPrompts.isNotEmpty);

      expect(llm.dreamPrompts, isEmpty);
      expect(chat.messages.any((m) => m.activeMetadata?['is_dream'] == true), isFalse);
    });
  });
}
