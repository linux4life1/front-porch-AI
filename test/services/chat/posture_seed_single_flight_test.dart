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

import 'dart:async';
import 'dart:convert';
import 'dart:io';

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
      return Directory.systemTemp.createTempSync('fpai_posture_seed1_').path;
    }
    return null;
  });
}

const _seeded = 'curled in the armchair';
const _afterReply = 'standing in the doorway';

class _GatedLlm extends LLMService {
  final gate = Completer<void>();

  int seedPostureCalls = 0;

  final List<String> chatPrompts = [];

  @override
  Stream<String> generateStream(GenerationParams params) async* {
    final p = params.prompt;

    if (params.systemPrompt != null) {
      chatPrompts.add('${params.systemPrompt}\n$p');
      yield '*She stops in the doorway on her way past.*';
      return;
    }

    if (p.contains('current physical position and stance')) {
      if (chatPrompts.isEmpty) {
        seedPostureCalls++;
        await gate.future;
        yield jsonEncode({'posture': _seeded});
        return;
      }
      yield jsonEncode({'posture': _afterReply});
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
  String get backendName => 'GatedLlm';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _setupPathProviderMock();

  test('sending while the greeting baseline is still seeding does not ask for a '
      'second opening position', () async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({'update_auto_check': false, 'realism_default': true});
    final db = AppDatabase.forTesting();
    final storage = StorageService();
    final llm = _GatedLlm();
    final chat = ChatService(KoboldService(storage), UserPersonaService(db), storage, WorldRepository(storage, db))
      ..setDatabase(db)
      ..setCharacterRepository(CharacterRepository(db, storage))
      ..testLlmServiceOverride = llm;
    await storage.initialized;

    await chat.setActiveCharacter(
      CharacterCard(
        name: 'Nia',
        description: 'Exists only inside the opening-seed race test.',
        firstMessage: 'She is rocking in the armchair when you walk in.',
      )..dbId = 'char-seed-race',
    );
    await chat.setRealismEnabled(true);
    await chat.startNewChat();

    for (var i = 0; i < 300 && llm.seedPostureCalls < 1; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(llm.seedPostureCalls, 1, reason: 'sanity: the greeting baseline must have asked, and be waiting');

    final send = chat.sendMessage('Morning.');

    for (var i = 0; i < 100 && llm.seedPostureCalls < 2; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    llm.gate.complete();
    await send;

    expect(
      llm.seedPostureCalls,
      1,
      reason:
          'THE RACE. Both callers check "is there a position on record?" and '
          'only the finished call ever writes one, so a send that lands '
          'while the baseline is still out spends a second request on the '
          'same question — and the two answers then race to become the '
          'position the whole conversation opens from.',
    );

    expect(chat.relationshipService.spatialStance, _afterReply);
    expect(
      llm.chatPrompts.single,
      contains('Position: $_seeded'),
      reason:
          'the send waited for the seed instead of duplicating it, so the '
          'opening reply is written from the seeded position',
    );

    await disposeChatThenCloseDb(chat, db);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
