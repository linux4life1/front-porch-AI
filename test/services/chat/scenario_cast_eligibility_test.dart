// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../../helpers/reprocess_needs_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupReprocessPathProviderMock();

  late ReprocessHarness h;
  setUp(() async {
    h = ReprocessHarness();
    addTearDown(h.dispose);
    await h.boot();
  });

  Future<CharacterCard> addFacilitator() async {
    final card = CharacterCard(
      name: 'Night Depot',
      firstMessage: 'The platform lights come on.',
      scenario: 'A station at the end of the line.',
    )..setScenarioCard(true, 'Leave the next move open.');
    await h.repo.addCharacter(card);
    return card;
  }

  test('Scenario cannot silently join as a Scene Guest', () async {
    await addFacilitator();
    final host = needsCard('Ayla');
    await h.repo.addCharacter(host);
    await h.chat.setActiveCharacter(host);
    await h.settleTurn();
    final count = h.chat.messages.length;

    await h.chat.sendMessage('/join Night Depot');
    expect(h.chat.guestActivityStatus, contains('/join --full Night Depot'));
    expect(h.chat.cast.map((member) => member.card.name), ['Ayla']);
    expect(h.chat.messages, hasLength(count));
  });

  test(
    'a same-name Character enters a fork under its own cast identity',
    () async {
      final facilitator = await addFacilitator();
      final keeper = needsCard(facilitator.name);
      await h.repo.addCharacter(keeper);
      h.chat.setGroupChatRepository(GroupChatRepository(h.storage, h.db));
      await h.chat.setActiveCharacter(facilitator);
      await h.settleTurn();
      final opening = h.chat.messages.single;

      await h.chat.joinFull(keeper);
      for (var i = 0; i < 400 && h.chat.entrancesInFlight; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(h.chat.entrancesInFlight, isFalse);
      await h.settleTurn();

      expect(h.chat.cast.map((member) => member.name), [
        facilitator.name,
        keeper.name,
      ]);
      final ordinary = h.chat.cast.last;
      expect(h.chat.messages.first.displayText, opening.displayText);
      expect(h.chat.messages.first.isScenarioProse, isTrue);
      expect(h.chat.messages, hasLength(2));
      final arrival = h.chat.messages.last;
      expect(arrival.characterId, ordinary.id);
      expect(arrival.isScenarioProse, isFalse);
    },
  );

  test('Director clears a held Scenario and lets a Character speak', () async {
    await h.groupWithTwoReplies();
    h.chat.setGroupChatRepository(GroupChatRepository(h.storage, h.db));
    final scenario = await addFacilitator();
    final beforeJoin = h.chat.messages.length;
    await h.chat.joinFull(scenario);
    await h.settleTurn();
    expect(
      h.chat.messages,
      hasLength(beforeJoin),
      reason: h.chat.guestActivityStatus,
    );
    final facilitator = h.chat.groupCharacters.singleWhere(
      (card) => card.name == scenario.name,
    );
    expect(facilitator.dbId, isNot(scenario.dbId));
    expect(
      h.chat.sessionGenSettings.groupScenarios.values.single.rules,
      scenario.facilitationRules,
    );

    expect(
      h.chat.cast.singleWhere((p) => p.card == facilitator).canQueue,
      isTrue,
    );
    h.chat.queueSpeaker(facilitator);
    expect(h.chat.queuedSpeaker?.name, scenario.name);
    final beforeExitBeat = h.chat.messages.length;
    expect(await h.chat.stepUserOffStage(), isTrue);
    await h.settleTurn();
    expect(h.chat.messages, hasLength(beforeExitBeat + 1));
    expect(h.chat.messages.last.sender, anyOf('Ayla', 'Bram'));
    expect(h.chat.messages.last.isScenarioProse, isFalse);
    expect(
      h.chat.cast.singleWhere((p) => p.card == facilitator).canQueue,
      isFalse,
    );
    expect(
      h.chat.cast.where((p) => p.canQueue).map((p) => p.name),
      unorderedEquals(['Ayla', 'Bram']),
    );
    expect(h.chat.queuedSpeaker, isNull);
    h.chat.queueSpeaker(facilitator);
    expect(h.chat.queuedSpeaker, isNull);
    expect(h.chat.guestActivityStatus, contains('Player mode'));
    await h.chat.sendMessage('/speak Night Depot');
    expect(h.chat.queuedSpeaker, isNull);

    final beforeNext = h.chat.messages.length;
    await h.chat.triggerNextCharacter();
    await h.settleTurn();
    expect(h.chat.messages, hasLength(beforeNext + 1));
    expect(h.chat.messages.last.sender, anyOf('Ayla', 'Bram'));
    expect(h.chat.messages.last.isScenarioProse, isFalse);

    h.chat.setObserverMode(false);
    h.chat.queueSpeaker(facilitator);
    await h.chat.sendMessage('I wait for the timetable to light up.');
    await h.settleTurn();
    expect(h.chat.messages.last.sender, scenario.name);
    expect(h.chat.messages.last.isScenarioProse, isTrue);

    h.chat.setObserverMode(true);
    final prior = List<ChatMessage>.of(h.chat.messages);
    await h.chat.sendMessage('/exit Night Depot');
    await h.settleTurn();
    expect(h.chat.groupCharacters, isNot(contains(facilitator)));
    expect(h.chat.messages, orderedEquals(prior));
    await h.chat.undoLastExit();
    expect(
      h.chat.groupCharacters.map((card) => card.name),
      contains(scenario.name),
    );
    expect(h.chat.messages, orderedEquals(prior));
  });

  test(
    'Continue stamps the active imported reply without replacing it',
    () async {
      final scenario = await addFacilitator();
      await h.chat.setActiveCharacter(scenario);
      const prefix = 'The platform lights come on.';
      final bytes = Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'messages': [
              {'name': 'User', 'is_user': true, 'mes': 'I wait.'},
              {'name': scenario.name, 'is_user': false, 'mes': prefix},
            ],
          }),
        ),
      );
      await h.chat.importChatPackage(bytes);
      final original = h.chat.messages.last;
      expect(original.isScenarioProse, isFalse);
      final count = h.chat.messages.length;

      await h.chat.continueGeneration();
      await h.settleTurn();

      expect(h.chat.messages, hasLength(count));
      expect(h.chat.messages.last, same(original));
      expect(h.chat.messages.last.isScenarioProse, isTrue);
      expect(h.chat.messages.last.displayText, startsWith(prefix));

      final imported = h.chat.currentSessionId!;
      await h.chat.startNewChat();
      await h.chat.loadSession(imported);
      expect(h.chat.messages.last.isScenarioProse, isTrue);
    },
  );
}
