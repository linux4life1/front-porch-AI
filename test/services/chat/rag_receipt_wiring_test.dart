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
import 'package:front_porch_ai/services/embedding_service.dart';
import 'package:front_porch_ai/services/memory_service.dart';
import '../../helpers/chat_db_teardown.dart';

void _setupPathProviderMock() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
    MethodCall call,
  ) async {
    if (call.method == 'getApplicationDocumentsDirectory') {
      return Directory.systemTemp.createTempSync('fpai_ragwire_').path;
    }
    return null;
  });
}

class _ScriptedLlm extends LLMService {
  final List<String> chatPrompts = [];

  static const _reply =
      '*She rocks slowly, the porch boards creaking under the runners, and '
      'talks about the garden, the neighbours, the way the light moves '
      'through the screen door in the late afternoon, unhurried. She lists '
      'the tomatoes that came in early, the fence post that needs setting, '
      'the dog two doors down that has learned to open the gate latch, the '
      'smell of cut grass drifting from the corner lot, and the way the '
      'cicadas start all at once as if someone threw a switch somewhere '
      'down the street, and she keeps talking, easy and unhurried, letting '
      'the evening stretch itself out as far as it will go.*';

  @override
  Stream<String> generateStream(GenerationParams params) async* {
    final p = params.prompt;
    if (params.systemPrompt != null) {
      chatPrompts.add(p);
      yield _reply;
      return;
    }
    if (p.contains('current physical position and stance')) {
      yield '{"posture": "none"}';
      return;
    }
    if (p.contains('minutes_elapsed')) {
      yield '{"minutes_elapsed": 5, "new_day": false}';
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

class _FakeMemory extends MemoryService {
  _FakeMemory(super.embedding, super.storage, super.db);

  String? lastQuery;

  @override
  Future<List<RetrievedMemory>> retrieve({
    required String queryText,
    required List<String> sourceCharacterIds,
    required String currentSessionId,
    int inContextStart = 0,
    int limit = 5,
    double minScore = MemoryService.kRagMinScore,
    Map<String, double>? characterPriorities,
    Set<String> sessionScopedCharacterIds = const {},
  }) async {
    lastQuery = queryText;
    return [
      RetrievedMemory(
        content: 'Nia: the porch swing creaked all night',
        characterId: 'c1',
        sessionId: currentSessionId,
        positionStart: 2,
        positionEnd: 2,
        score: 0.95,
      ),
      RetrievedMemory(
        content: 'You: remember the red kite on the pier',
        characterId: 'c1',
        sessionId: 'some-other-session',
        positionStart: 7,
        positionEnd: 7,
        score: 0.9,
      ),
    ];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _setupPathProviderMock();

  late AppDatabase db;
  late StorageService storage;
  late ChatService chat;
  late _ScriptedLlm llm;
  late _FakeMemory memory;

  setUp(() async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({
      'update_auto_check': false,
      'realism_default': true,
      'rag_enabled': true,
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
    memory = _FakeMemory(EmbeddingService(storage), storage, db);
    chat.setMemoryService(memory);
  });

  tearDown(() => disposeChatThenCloseDb(chat, db));

  test('retrieved lines reach the prompt day-stamped in story order, the query '
      'sees photo markers, and the receipt lands in message metadata', () async {
    final card = CharacterCard(
      name: 'Nia',
      description: 'Exists only inside the RAG wiring test.',
      firstMessage: 'The porch light hums in the dusk.',
      frontPorchExtensions: FrontPorchExtensions(realismEnabled: true, needsSimEnabled: false, chaosModeEnabled: false),
    )..dbId = 'char-ragwire-1';
    await chat.setActiveCharacter(card);

    await db.insertSession(SessionsCompanion.insert(id: 'sess-ragwire', characterId: const Value('char-ragwire-1')));
    for (var i = 0; i < 24; i++) {
      final isUser = i.isOdd;
      await db.insertMessage(
        MessagesCompanion.insert(
          id: 'seed-$i',
          sessionId: 'sess-ragwire',
          position: i,
          sender: isUser ? 'You' : 'Nia',
          isUser: isUser,
          swipes: Value('["${_ScriptedLlm._reply.replaceAll('*', '')}"]'),
          metadata: i == 2 ? const Value('{"realism_state":{"dayCount":1}}') : const Value.absent(),
        ),
      );
    }
    await chat.loadSession('sess-ragwire');
    expect(chat.messages, hasLength(24), reason: 'the seed must load');

    final photoMsg = chat.messages.lastWhere((m) => m.isUser);
    photoMsg.activeMetadata ??= {};
    photoMsg.activeMetadata!['is_user_image'] = true;
    photoMsg.activeMetadata!['image_caption'] = 'a red kite over the bay';

    await chat.sendMessage('That photo was from our last trip, remember what you said?');

    expect(
      memory.lastQuery,
      isNotNull,
      reason:
          'the retrieval gate never opened — the transcript did not '
          'outgrow the context, so nothing here was actually tested',
    );
    expect(
      memory.lastQuery,
      contains('[shared a photo: a red kite over the bay]'),
      reason:
          'THE QUERY SWITCH. displayText carries no photo marker, so a '
          'query built from it cannot retrieve what a photo-centered '
          'exchange is about.',
    );

    final prompt = llm.chatPrompts.last;
    expect(
      prompt,
      contains('from earlier'),
      reason:
          'gist-first frame — the old "Exact earlier lines … in story '
          'order" dump is no longer the normal (or quote-reach) header',
    );
    expect(prompt, isNot(contains('Exact earlier lines')));
    const otherLine = '- (another chat) You: remember the red kite';
    const ownLine = '- (Day 1) Nia: the porch swing creaked all night';
    expect(prompt, contains(otherLine));
    expect(
      prompt,
      contains(ownLine),
      reason:
          'the own-chat line must carry the story day its source message '
          'was written on (realism_state.dayCount at position 2)',
    );
    expect(
      prompt.indexOf(otherLine),
      lessThan(prompt.indexOf(ownLine)),
      reason:
          'DISPLAY ORDER. The own-chat memory outscores the cross-chat one '
          '(0.95 vs 0.9), so relevance order would render it first — '
          'story order puts the cross-chat line first. If this fails, the '
          'chronological reorder is gone and lines compete with the '
          'recap\'s timeline again.',
    );

    final receipt = chat.lastRagReceipt;
    expect(receipt, isNotNull);
    expect(receipt!['found'], 2);
    expect(receipt['journal_deduped'], 0);
    expect(receipt['budget_trimmed'], 0);
    final lines = receipt['injected'] as List;
    expect(lines, hasLength(2));
    expect((lines[0] as Map)['other_chat'], true);
    expect((lines[1] as Map)['day'], 1);
    expect((lines[1] as Map)['pos'], 2);
    final reply = chat.messages.lastWhere((m) => !m.isUser);
    expect(reply.activeMetadata?['rag_receipt'], isNotNull);
  });

  test('a turn with nothing dropped stamps no receipt', () async {
    final card = CharacterCard(
      name: 'Nia',
      description: 'Exists only inside the RAG wiring test.',
      firstMessage: 'The porch light hums in the dusk.',
      frontPorchExtensions: FrontPorchExtensions(realismEnabled: true, needsSimEnabled: false, chaosModeEnabled: false),
    )..dbId = 'char-ragwire-2';
    await chat.setActiveCharacter(card);

    await chat.sendMessage('Evening. Mind if I sit?');

    expect(memory.lastQuery, isNull);
    expect(
      chat.lastRagReceipt,
      isNull,
      reason:
          'no retrieval ran, so the panel must say "no lookup needed" — a '
          'phantom receipt here would be the black box lying in the other '
          'direction',
    );
  });
}
