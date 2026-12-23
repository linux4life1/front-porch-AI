// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Newly generated AI swipes stamp generation metadata into swipeMetadata.
// Continue keeps the original stamp. Regen writes a new swipe stamp.
// Schema version is unchanged.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/generation_metadata.dart';
import 'package:front_porch_ai/services/services.dart';

import '../../helpers/chat_db_teardown.dart';
import '../../helpers/chat_service_harness.dart';

void _setupPathProviderMock() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'getApplicationDocumentsDirectory') {
          return Directory.systemTemp.createTempSync('fpai_stamp_').path;
        }
        return null;
      });
}

class _ScriptedLlm extends LLMService {
  String replyText = 'The porch light hums.';

  @override
  Stream<String> generateStream(GenerationParams params) async* {
    yield replyText;
  }

  @override
  Future<LlmToolResponse?> generateWithTools(
    GenerationParams params,
    List<Map<String, dynamic>> tools,
  ) async {
    return LlmToolResponse(calls: const [], text: replyText);
  }

  @override
  bool get isReady => true;

  @override
  String get backendName => 'ScriptedLlm';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _setupPathProviderMock();

  late AppDatabase db;
  late StorageService storage;
  late ChatService chat;
  late _ScriptedLlm llm;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({
      'update_auto_check': false,
      'realism_default': false,
      'pockets_enabled': false,
      'journal_enabled': false,
    });
    db = AppDatabase.forTesting();
    storage = StorageService();
    llm = _ScriptedLlm();
    chat = buildTestChatService(
      db,
      storage,
      repository: CharacterRepository(db, storage),
      llm: llm,
    );
    await storage.initialized;
    await storage.backendSettings.setBackendType('openRouter');
    await storage.backendSettings.setRemoteModelName('scripted/remote-model');
    await storage.webSearchSettings.setWebSearchDefault(false);
  });

  tearDown(() => disposeChatThenCloseDb(chat, db));

  CharacterCard card() => CharacterCard(
    name: 'Mara',
    description: 'Stamp test card.',
    firstMessage: 'Evening.',
    frontPorchExtensions: FrontPorchExtensions(
      realismEnabled: false,
      needsSimEnabled: false,
      chaosModeEnabled: false,
    ),
  )..dbId = 'char-stamp-1';

  Future<void> drainTurn() async {
    for (
      var i = 0;
      i < 400 && (chat.isGenerating || chat.isSettlingTurn);
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }

  test(
    'a new AI swipe stores generation metadata without a schema bump',
    () async {
      expect(db.schemaVersion, 80);
      await chat.setActiveCharacter(card());
      await chat.sendMessage('Hello');
      await drainTurn();

      final reply = chat.messages.last;
      expect(reply.isUser, isFalse);
      final gen = generationMetaOf(reply);
      expect(gen, isNotNull);
      expect(gen!['backend'], 'OpenRouter');
      expect(gen['model_name'], 'scripted/remote-model');
      expect(gen.containsKey('sha256'), isFalse);
      expect(gen.containsKey('header_fingerprint'), isFalse);
      expect(gen.containsKey('kv_cache'), isFalse);
      expect(gen.containsKey('swa'), isFalse);
      expect(reply.swipeMetadata, isNotEmpty);
      expect(reply.swipeMetadata.first?[kGenerationMeta], isA<Map>());
    },
  );

  test('Continue keeps the original swipe generation stamp', () async {
    await chat.setActiveCharacter(card());
    await chat.sendMessage('Hello');
    await drainTurn();
    final before = Map<String, dynamic>.from(
      generationMetaOf(chat.messages.last)!,
    );

    llm.replyText = ' More from the same swipe.';
    await chat.continueGeneration();
    await drainTurn();

    expect(chat.messages.last.swipes, hasLength(1));
    expect(generationMetaOf(chat.messages.last), before);
  });

  test('regen writes a new swipe stamp and leaves the earlier swipe metadata in place', () async {
    await chat.setActiveCharacter(card());
    await chat.sendMessage('Hello');
    await drainTurn();
    final first = Map<String, dynamic>.from(
      generationMetaOf(chat.messages.last)!,
    );

    await storage.backendSettings.setRemoteModelName('scripted/other-model');
    llm.replyText = 'A different take.';
    await chat.regenerateLastMessage();
    await drainTurn();

    final reply = chat.messages.last;
    expect(reply.swipes.length, greaterThan(1));
    expect(reply.swipeMetadata.length, reply.swipes.length);
    final original = reply.swipeMetadata.first?[kGenerationMeta] as Map?;
    expect(original?['model_name'], first['model_name']);
    final latest = generationMetaOf(reply);
    expect(latest?['model_name'], 'scripted/other-model');
  });
}
