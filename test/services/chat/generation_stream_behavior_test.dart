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

import '../../../integration_test/support/fake_backend.dart';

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

void _resetPrefs() {
  SharedPreferences.setMockInitialValues({'update_auto_check': false, 'realism_default': false});
}

Future<({AppDatabase db, ChatService chat, StorageService storage})> _buildRealismOffChat(OpenRouterService llm) async {
  final db = AppDatabase.forTesting();
  final storage = StorageService();
  final personas = UserPersonaService(db);
  final worlds = WorldRepository(storage, db);
  final chat = ChatService(KoboldService(storage), personas, storage, worlds)
    ..setDatabase(db)
    ..testLlmServiceOverride = llm;
  await storage.initialized;
  await storage.backendSettings.setReasoningEnabled(true);
  await chat.setActiveCharacter(
    CharacterCard(
      name: 'Jennifer',
      description: 'Exists only inside the generation-stream unit test.',
      firstMessage: 'Welcome to the porch.',
      frontPorchExtensions: FrontPorchExtensions(
        realismEnabled: false,
        needsSimEnabled: false,
        chaosModeEnabled: false,
      ),
    )..dbId = 'char-genstream',
  );
  return (db: db, chat: chat, storage: storage);
}

Future<HttpServer> _startAlwaysFailingBackend(String rawMessage) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((req) async {
    if (req.uri.path == '/v1/chat/completions') {
      req.response.statusCode = HttpStatus.internalServerError;
      req.response.headers.contentType = ContentType.json;
      req.response.write(
        jsonEncode({
          'error': {'message': rawMessage},
        }),
      );
    } else {
      req.response.statusCode = HttpStatus.notFound;
    }
    await req.response.close();
  });
  return server;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _setupPathProviderMock();

  test('a stop-sequence-looking line inside an open <think> block survives '
      'the mid-stream trim scan', () async {
    HttpOverrides.global = null;
    _resetPrefs();
    final backend = await FakeBackendServer.start(
      replyPieces: [
        '<think>\n',
        'Jennifer: quick note - remember to smile.\n',
        '</think>\nHey there! Glad you stopped by the porch.',
      ],
    );
    final llm = OpenRouterService(apiUrl: '${backend.baseUrl}/v1', modelName: 'smoke-model');
    final h = await _buildRealismOffChat(llm);
    addTearDown(() async {
      h.chat.dispose();
      await backend.close();
      await h.db.close();
    });

    await h.chat.sendMessage('Hi Jennifer, how are you tonight?');

    final msg = h.chat.messages.last;
    expect(msg.isUser, isFalse);
    expect(
      msg.text,
      contains('Jennifer: quick note - remember to smile.'),
      reason:
          'the stop-sequence-looking line inside the open <think> block '
          'must survive — trimming it here is the pre-fix bug the '
          'think-aware scan guard exists to prevent',
    );
    expect(
      msg.thinkingContent,
      contains('Jennifer: quick note'),
      reason: 'the thought must still be extractable for the UI panel',
    );
    expect(
      msg.displayText,
      'Hey there! Glad you stopped by the porch.',
      reason:
          'the visible bubble must show only the post-</think> reply, '
          'untouched by the stop scan that correctly fired AFTER the close',
    );
    expect(h.chat.isGenerating, isFalse);
    expect(h.chat.isSettlingTurn, isFalse);
    expect(backend.chatRequests, 1, reason: 'exactly one real generation call, no eval traffic');
    expect(backend.unexpectedPaths, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('a reply that ends still inside an open <think> gets the closing tag '
      'salvaged', () async {
    HttpOverrides.global = null;
    _resetPrefs();
    final backend = await FakeBackendServer.start(
      replyPieces: ['<think>\n', 'Wondering how to phrase this, but the connection drops here...'],
    );
    final llm = OpenRouterService(apiUrl: '${backend.baseUrl}/v1', modelName: 'smoke-model');
    final h = await _buildRealismOffChat(llm);
    addTearDown(() async {
      h.chat.dispose();
      await backend.close();
      await h.db.close();
    });

    await h.chat.sendMessage('Are you still with me?');

    final msg = h.chat.messages.last;
    expect(msg.isUser, isFalse);
    expect(
      msg.text.trim(),
      endsWith('</think>'),
      reason:
          'the persisted raw text must be balanced — an unclosed <think> '
          'left as-is would strand the message empty on every future '
          'render/reload',
    );
    expect(
      '<think>'.allMatches(msg.text.toLowerCase()).length,
      1,
      reason: 'salvage must add exactly one closing tag, not double it up',
    );
    expect('</think>'.allMatches(msg.text.toLowerCase()).length, 1);
    expect(
      msg.thinkingContent,
      contains('connection drops here'),
      reason: 'the stranded thought must still render as the collapsible',
    );
    expect(msg.displayText, isEmpty, reason: 'nothing followed the (now-closed) think block');
    expect(h.chat.isGenerating, isFalse);
    expect(h.chat.isSettlingTurn, isFalse);
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('an output-sanitizer rule that would wipe a non-empty reply keeps the '
      'original text', () async {
    HttpOverrides.global = null;
    _resetPrefs();
    final backend = await FakeBackendServer.start(
      replyPieces: ['The porch swing creaks softly in the evening breeze.'],
    );
    final llm = OpenRouterService(apiUrl: '${backend.baseUrl}/v1', modelName: 'smoke-model');
    final h = await _buildRealismOffChat(llm);
    addTearDown(() async {
      h.chat.dispose();
      await backend.close();
      await h.db.close();
    });

    await h.storage.generationSettings.setOutputSanitizerEnabled(true);
    await h.storage.generationSettings.setOutputSanitizerRules(const [
      OutputSanitizerRule(id: 0, find: r'\a+', replace: ''),
    ]);

    await h.chat.sendMessage('Tell me about the porch.');

    final msg = h.chat.messages.last;
    expect(msg.isUser, isFalse);
    expect(
      msg.text,
      'The porch swing creaks softly in the evening breeze.',
      reason:
          'a sanitizer rule that reduces the whole reply to nothing must '
          'be overridden — the user must never lose an entire reply to a '
          'runaway find/replace rule',
    );
    expect(h.chat.isGenerating, isFalse);
    expect(h.chat.isSettlingTurn, isFalse);
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('a backend failure maps to its friendly message, not the raw exception, '
      'and the turn fully settles', () async {
    HttpOverrides.global = null;
    _resetPrefs();
    const rawFailure = 'Request timed out waiting for the model to respond.';
    final server = await _startAlwaysFailingBackend(rawFailure);
    final llm = OpenRouterService(apiUrl: 'http://127.0.0.1:${server.port}/v1', modelName: 'smoke-model');
    final h = await _buildRealismOffChat(llm);
    addTearDown(() async {
      h.chat.dispose();
      await server.close(force: true);
      await h.db.close();
    });

    await h.chat.sendMessage('Hello? Anyone home?');

    final msg = h.chat.messages.last;
    expect(msg.sender, 'System');
    expect(
      msg.text,
      'Request timed out. The model may be too large or the server too '
      'slow.',
      reason:
          'the raw "API error: $rawFailure" text must be MAPPED to the '
          'friendly copy before it reaches the chat — a user with zero '
          'technical knowledge must be able to read this',
    );
    expect(msg.text, isNot(contains('API error')));
    expect(msg.text, isNot(contains('Exception')));
    expect(h.chat.isGenerating, isFalse, reason: 'a failed generation must not leave the send button dead');
    expect(
      h.chat.isSettlingTurn,
      isFalse,
      reason:
          'a failed generation must fully release the settling hold — a '
          'latched flag here would wedge every later action',
    );
  }, timeout: const Timeout(Duration(minutes: 1)));
}
