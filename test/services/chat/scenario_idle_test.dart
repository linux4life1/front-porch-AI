// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

import '../../helpers/reprocess_needs_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupReprocessPathProviderMock();

  test(
    'returning to a Scenario chat cannot stage an idle clock advance',
    () async {
      final h = ReprocessHarness();
      addTearDown(h.dispose);
      await h.boot();
      await h.storage.generationSettings.setDynamicResponses(true);
      await h.storage.generationSettings.setDynamicResponseInterval(3600);
      await h.storage.generationSettings.setDynamicResponsePacePeriods(1);
      final card = CharacterCard(
        name: 'Night Depot',
        firstMessage: 'The lights are on.',
      )..setScenarioCard(true, 'Ask where the player wants to go.');
      await h.repo.addCharacter(card);
      await h.chat.setActiveCharacter(card);
      await h.chat.setPassageOfTimeEnabled(true);
      expect(h.chat.controlsDoor.clockRunning, isTrue);
      await h.chat.sendMessage('I wait on the platform.');
      await h.settleTurn();
      expect(h.chat.messages.last.isScenarioProse, isTrue);
      final before = h.chat.timeService.clock;
      final length = h.chat.messages.length;

      h.chat.pauseDynamicResponses();
      h.chat.resumeDynamicResponses();
      h.chat.debugFireIdleTimerForTest();
      await h.settleTurn();

      expect(h.chat.timeService.clock, before);
      expect(h.chat.messages.length, length);
    },
  );
  test('idle can pick a speaker in a Random legacy Character group', () async {
    final h = ReprocessHarness();
    addTearDown(h.dispose);
    await h.boot();
    await h.groupWithTwoReplies();
    h.chat.activeGroup!.turnOrder = TurnOrder.random;
    expect(h.chat.nextCharacter, isNull);
    await h.storage.generationSettings.setDynamicResponses(true);
    await h.storage.generationSettings.setDynamicResponseInterval(3600);

    final before = h.chat.messages.length;
    h.chat.debugFireIdleTimerForTest();
    await h.settleTurn();

    expect(h.chat.messages.length, before + 1);
    expect(h.chat.messages.last.sender, anyOf('Ayla', 'Bram'));
  });
}
