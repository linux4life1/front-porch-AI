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
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chat/chat.dart' show kEvalClampMarker, kEvalMessageCharCap;
import '../../helpers/chat_db_teardown.dart';

void _setupPathProviderMock() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
    MethodCall call,
  ) async {
    if (call.method == 'getApplicationDocumentsDirectory') {
      return Directory.systemTemp.createTempSync('fpai_promise_').path;
    }
    return null;
  });
}

final String _novellaWithPromise =
    '*She rocks slowly and talks about the garden. '
    '${'The porch boards creak under the runners as the evening light moves '
            'through the screen door, unhurried and warm. ' * 180}'
    'Then she looks up.* I promise to call you at noon tomorrow.';

class _ScriptedLlm extends LLMService {
  final List<String> promisePrompts = [];

  @override
  Stream<String> generateStream(GenerationParams params) async* {
    final p = params.prompt;
    if (params.systemPrompt != null) {
      yield _novellaWithPromise;
      return;
    }
    if (p.contains('You track PROMISES and commitments')) {
      promisePrompts.add(p);
      yield 'NONE';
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

  late AppDatabase db;
  late StorageService storage;
  late ChatService chat;
  late _ScriptedLlm llm;

  setUp(() async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({
      'update_auto_check': false,
      'realism_default': false,
      'promise_ledger_enabled': true,
      'journal_enabled': true,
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

  test('the promise prompt carries the clamped window, and the tail promise '
      'survives the clamp', () async {
    final card = CharacterCard(
      name: 'Nia',
      description: 'Exists only inside the promise-window test.',
      firstMessage: 'The porch light hums in the dusk.',
      frontPorchExtensions: FrontPorchExtensions(
        realismEnabled: false,
        needsSimEnabled: false,
        chaosModeEnabled: false,
      ),
    )..dbId = 'char-promise-1';
    await chat.setActiveCharacter(card);

    await chat.sendMessage('Will you call me tomorrow?');
    final deadline = DateTime.now().add(const Duration(seconds: 20));
    while (llm.promisePrompts.isEmpty && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }

    expect(
      llm.promisePrompts,
      hasLength(1),
      reason:
          'ledger + journal are on and the exchange contains "I promise" — '
          'the pass must fire exactly once for the reply',
    );
    final prompt = llm.promisePrompts.single;
    expect(
      prompt,
      contains(kEvalClampMarker),
      reason:
          'THE DIET. The old inline window shipped the full 21k-char '
          'novella — 38.3k chars of prompt for a 59-char verdict in the '
          'maintainer\'s own log.',
    );
    expect(
      prompt.length,
      lessThan(2 * kEvalMessageCharCap + 4000),
      reason: 'window ≈ one clamped reply + the short user turn + rubric',
    );
    expect(
      prompt,
      contains('I promise to call you at noon tomorrow'),
      reason:
          'the commitment sits at the reply\'s TAIL — a clamp that ate the '
          'tail would silently kill promise detection for verbose models',
    );
  });
}
