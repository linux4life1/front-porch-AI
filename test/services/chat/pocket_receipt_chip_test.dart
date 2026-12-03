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
import '../../helpers/chat_db_teardown.dart';

void _setupPathProviderMock() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
    MethodCall call,
  ) async {
    if (call.method == 'getApplicationDocumentsDirectory') {
      return Directory.systemTemp.createTempSync('fpai_pchip_').path;
    }
    return null;
  });
}

class _ScriptedLlm extends LLMService {
  int pocketsCalls = 0;

  @override
  Stream<String> generateStream(GenerationParams params) async* {
    if (params.systemPrompt != null) {
      yield '*She scoops the car keys off the rail.*';
      return;
    }
    if (params.prompt.contains('inventory_ops')) {
      pocketsCalls++;
      yield '{"inventory_ops":[{"op":"pickup","item":"car keys"}]}';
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

  Future<void> boot({required bool realism}) async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({
      'update_auto_check': false,
      'realism_default': realism,
      'pockets_enabled': true,
      'journal_enabled': false,
    });
    db = AppDatabase.forTesting();
    storage = StorageService();
    llm = _ScriptedLlm();
    chat = ChatService(KoboldService(storage), UserPersonaService(db), storage, WorldRepository(storage, db))
      ..setDatabase(db)
      ..setCharacterRepository(CharacterRepository(db, storage))
      ..testLlmServiceOverride = llm;
    await storage.initialized;
  }

  tearDown(() => disposeChatThenCloseDb(chat, db));

  Future<void> drainTurn() async {
    for (var i = 0; i < 400 && (chat.isGenerating || chat.isSettlingTurn); i++) {
      await Future<void>.delayed(Duration.zero);
    }
    for (var i = 0; i < 50; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  CharacterCard card(bool realism) => CharacterCard(
    name: 'Mara',
    description: 'Exists only inside the pocket-receipt test.',
    firstMessage: 'The porch light hums.',
    frontPorchExtensions: FrontPorchExtensions(
      realismEnabled: realism,
      needsSimEnabled: false,
      chaosModeEnabled: false,
    ),
  )..dbId = 'char-pchip-1';

  Future<List<String>> receiptsOnLastReply() async {
    await chat.sendMessage('What did you just pick up?');
    await drainTurn();
    final last = chat.messages.last;
    expect(llm.pocketsCalls, greaterThan(0), reason: 'the pass must have run');
    final chips = last.activeMetadata?['pocket_changes'];
    return chips is List ? chips.whereType<String>().toList() : const [];
  }

  test('with Realism ON — the case that was broken — the chip is on the map '
      'the bubble reads', () async {
    await boot(realism: true);
    await chat.setActiveCharacter(card(true));

    expect(
      await receiptsOnLastReply(),
      ['picked up: car keys'],
      reason:
          'message_bubble renders activeMetadata; a receipt parked on the '
          'shared base map is invisible once this swipe has its own map',
    );
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('with Realism OFF the chip is still there (no regression on the path '
      'that accidentally worked)', () async {
    await boot(realism: false);
    await chat.setActiveCharacter(card(false));

    expect(await receiptsOnLastReply(), ['picked up: car keys']);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
