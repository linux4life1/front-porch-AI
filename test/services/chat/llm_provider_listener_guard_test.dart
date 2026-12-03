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
import 'package:front_porch_ai/services/services.dart';

class _CountingLlmProvider extends LLMProvider {
  _CountingLlmProvider(super.kobold, super.openRouter, super.storage, super.backend);

  int registered = 0;

  @override
  void addListener(VoidCallback listener) {
    registered++;
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    registered--;
    super.removeListener(listener);
  }

  bool get anyListeners => hasListeners;
}

void _setupPathProviderMock() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
    MethodCall call,
  ) async {
    if (call.method == 'getApplicationDocumentsDirectory') {
      return Directory.systemTemp.createTempSync('fpai_llmlisten_').path;
    }
    return null;
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _setupPathProviderMock();

  test('setLLMProvider is idempotent, and swapping providers unhooks the old one', () async {
    SharedPreferences.setMockInitialValues({'update_auto_check': false});
    final db = AppDatabase.forTesting();
    final storage = StorageService();
    await storage.initialized;
    final kobold = KoboldService(storage);
    final backend = BackendManager(storage);

    final first = _CountingLlmProvider(kobold, OpenRouterService(), storage, backend);
    final second = _CountingLlmProvider(kobold, OpenRouterService(), storage, backend);

    final chat = ChatService(kobold, UserPersonaService(db), storage, WorldRepository(storage, db))..setDatabase(db);

    for (var i = 0; i < 5; i++) {
      chat.setLLMProvider(first);
    }
    expect(
      first.registered,
      1,
      reason:
          'THE BUG: five ProxyProvider updates meant five copies of the same '
          'callback, and every Kobold log line then dispatched all of them',
    );

    chat.setLLMProvider(second);
    expect(first.registered, 0, reason: 'the old provider must be unhooked, like setCharacterRepository');
    expect(first.anyListeners, isFalse, reason: 'the removal must MATCH — not just be attempted');
    expect(second.registered, 1);

    chat.dispose();
    expect(second.registered, 0, reason: 'dispose removes the single registration it left behind');
    expect(second.anyListeners, isFalse);

    first.dispose();
    second.dispose();
    await db.close();
  });
}
