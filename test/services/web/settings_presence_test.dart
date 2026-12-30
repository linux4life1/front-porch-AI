// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The web settings relay carries Group presence context in both directions:
// the snapshot reports the stored preference under realism, and the writer
// persists a realism.groupPresenceContextEnabled update.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/facade/settings_facade.dart';

import '../../golden/support/creator_test_support.dart';
import '../../golden/support/fakes.dart';

class _Llm extends FakeLLMProvider {
  final OpenRouterService remote = OpenRouterService();

  @override
  OpenRouterService get openRouterService => remote;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupPathProviderMock();

  test('away self-care has no separate preference even for older clients', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    addTearDown(storage.dispose);
    await storage.initialized;
    final llm = _Llm();
    addTearDown(llm.dispose);
    final facade = SettingsFacade(storage, llm);
    await facade.update({
      'realism': {'groupPresenceContextEnabled': true, 'awaySelfCareEnabled': false},
    });
    expect(facade.read()['realism'], isNot(contains('awaySelfCareEnabled')));
    expect(storage.memorySettings.groupPresenceContextEnabled, isTrue);
    expect((await SharedPreferences.getInstance()).containsKey('away_self_care_enabled'), isFalse);
  });

  test(
    'settings snapshot and writer round-trip group presence context',
    () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();
      addTearDown(storage.dispose);
      await storage.initialized;
      final llm = _Llm();
      addTearDown(llm.dispose);
      final facade = SettingsFacade(storage, llm);

      final initial = facade.read();
      final initialRealism = initial['realism'] as Map<String, dynamic>;
      expect(initialRealism['groupPresenceContextEnabled'], isFalse);

      await facade.update({
        'realism': {'groupPresenceContextEnabled': true},
      });
      expect(storage.memorySettings.groupPresenceContextEnabled, isTrue);
      final after = facade.read();
      final afterRealism = after['realism'] as Map<String, dynamic>;
      expect(afterRealism['groupPresenceContextEnabled'], isTrue);

      await facade.update({
        'realism': {'groupPresenceContextEnabled': false},
      });
      expect(storage.memorySettings.groupPresenceContextEnabled, isFalse);
      final off = facade.read();
      final offRealism = off['realism'] as Map<String, dynamic>;
      expect(offRealism['groupPresenceContextEnabled'], isFalse);
    },
  );

  test(
    'settings writer ignores a non-boolean group presence context value',
    () async {
      SharedPreferences.setMockInitialValues({
        'group_presence_context_enabled': true,
      });
      final storage = StorageService();
      addTearDown(storage.dispose);
      await storage.initialized;
      final llm = _Llm();
      addTearDown(llm.dispose);
      final facade = SettingsFacade(storage, llm);

      await facade.update({
        'realism': {'groupPresenceContextEnabled': 'yes'},
      });
      expect(storage.memorySettings.groupPresenceContextEnabled, isTrue);
      final after = facade.read();
      final realism = after['realism'] as Map<String, dynamic>;
      expect(realism['groupPresenceContextEnabled'], isTrue);
    },
  );
}
