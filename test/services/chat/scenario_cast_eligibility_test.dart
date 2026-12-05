// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../../helpers/reprocess_needs_harness.dart';

class _ContinuationTransport extends RecordingLlm {
  final requests = <GenerationParams>[];
  final drafts = <String>[];
  FutureOr<void> Function(int)? beforeDraft;
  GenerationParams? get request => requests.lastOrNull;

  @override
  Stream<String> generateStream(GenerationParams params) async* {
    requests.add(params);
    if (drafts.isNotEmpty) mouth = drafts.removeAt(0);
    await beforeDraft?.call(requests.length);
    yield* super.generateStream(params);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupReprocessPathProviderMock();

  late ReprocessHarness h;
  late KoboldService kobold;
  setUp(() async {
    h = ReprocessHarness();
    addTearDown(h.dispose);
    await h.boot(buildKobold: (storage) => kobold = KoboldService(storage));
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

  test(
    'Scenario edit survives Continue prompt preparation and reopen',
    () async {
      final scenario = await addFacilitator();
      await h.chat.setActiveCharacter(scenario);
      final reply = h.chat.messages.last;
      final index = h.chat.messages.length - 1;
      final session = h.chat.currentSessionId!;
      final preparing = Completer<void>();
      final finish = Completer<void>();
      final tokenizer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => tokenizer.close(force: true));
      tokenizer.listen((request) async {
        final body = await utf8.decoder.bind(request).join();
        if (request.uri.path == '/api/extra/tokencount') {
          if (!preparing.isCompleted &&
              body.contains('Extend the preceding narrator reply')) {
            preparing.complete();
            await finish.future;
          }
          request.response.write(
            jsonEncode({'value': (body.length / 4).ceil()}),
          );
        } else {
          request.response.statusCode = HttpStatus.notFound;
        }
        await request.response.close();
      });
      kobold.setBaseUrl('http://127.0.0.1:${tokenizer.port}');
      final turn = h.chat.continueGeneration();
      const edit = 'The platform lights are switched off.';
      try {
        await preparing.future.timeout(const Duration(seconds: 3));
        h.chat.editMessage(index, edit);
      } finally {
        finish.complete();
        await turn;
      }
      expect(reply.displayText, edit);
      await h.chat.startNewChat();
      await h.chat.loadSession(session);
      expect(h.chat.messages.last.displayText, edit);
    },
  );

  for (final editDuring in [1, 2]) {
    test(
      'Scenario edit survives Continue attempt $editDuring and reopen',
      () async {
        final scenario = await addFacilitator();
        await h.chat.setActiveCharacter(scenario);
        final reply = h.chat.messages.last;
        final count = h.chat.messages.length;
        final session = h.chat.currentSessionId!;
        final drafting = Completer<void>();
        final finish = Completer<void>();
        const rejected = 'You press the emergency button.';
        const safeBeat = 'The lantern flickers twice.';
        final transport = _ContinuationTransport()
          ..drafts.addAll([rejected, safeBeat])
          ..beforeDraft = (attempt) async {
            if (attempt != editDuring) return;
            drafting.complete();
            await finish.future;
          };
        h.chat.testLlmServiceOverride = transport;
        final stream = <String>[];
        final subscription = h.chat.tokenStream.listen(stream.add);
        addTearDown(subscription.cancel);
        final turn = h.chat.continueGeneration();
        const edited = 'The old sign falls. A painted arrow points east.';
        try {
          await drafting.future.timeout(const Duration(seconds: 3));
          h.chat.editMessage(h.chat.messages.length - 1, edited);
          expect(reply.displayText, edited);
        } finally {
          finish.complete();
        }
        await turn;
        await h.settleTurn();
        expect(h.chat.isGenerating, isFalse);
        expect(transport.requests, hasLength(editDuring));
        expect(h.chat.messages, hasLength(count));
        expect(h.chat.messages.last, same(reply));
        expect(stream.where((chunk) => chunk == '__DONE__'), hasLength(1));
        expect(stream.join(), isNot(contains(safeBeat)));
        expect(stream.join(), isNot(contains(rejected)));
        await h.chat.startNewChat();
        await h.chat.loadSession(session);
        expect(h.chat.messages.last.displayText, edited);
      },
    );
  }

  test(
    'Scenario Continue retries a new sentence after a dangling subject',
    () async {
      final scenario = await addFacilitator();
      await h.chat.setActiveCharacter(scenario);
      const prefix = 'Two mechanics wait beside the lantern. They';
      h.chat.editMessage(h.chat.messages.length - 1, prefix);
      final transport = _ContinuationTransport()
        ..drafts.addAll([
          'The shadow shifts across the platform.',
          'lift the lantern as the platform goes dark.',
        ]);
      h.chat.testLlmServiceOverride = transport;

      await h.chat.continueGeneration();
      await h.settleTurn();

      expect(transport.requests, hasLength(2));
      expect(
        h.chat.messages.last.displayText,
        '$prefix lift the lantern as the platform goes dark.',
      );
    },
  );

  test('Scenario keeps a safe retry after a completed quotation', () async {
    final scenario = await addFacilitator();
    await h.chat.setActiveCharacter(scenario);
    const prefix = 'The radio crackles as you call out, “Is anyone there?”';
    h.chat.editMessage(h.chat.messages.length - 1, prefix);
    const worldBeat = 'Water rises around the radio.';
    final transport = _ContinuationTransport()
      ..drafts.addAll([
        '“Hello?” your voice echoes through the room.',
        worldBeat,
      ]);
    h.chat.testLlmServiceOverride = transport;
    await h.chat.continueGeneration();
    await h.settleTurn();
    expect(transport.requests, hasLength(2));
    expect(h.chat.messages.last.displayText, '$prefix $worldBeat');
  });

  test(
    'Scenario Send and regenerate keep unchosen player details out',
    () async {
      final scenario = await addFacilitator();
      await h.chat.setActiveCharacter(scenario);
      const rejected = 'Snow crunches beneath your boots.';
      const accepted = 'A lantern flickers above the station door.';
      final transport = _ContinuationTransport()
        ..drafts.addAll([
          rejected,
          accepted,
          rejected,
          'Wind rattles the ticket window. $rejected',
        ]);
      h.chat.testLlmServiceOverride = transport;
      final stream = <String>[];
      final subscription = h.chat.tokenStream.listen(stream.add);
      addTearDown(subscription.cancel);
      await h.chat.sendMessage('Start at a snowy station after dark.');
      await h.settleTurn();
      expect(h.chat.messages.last.displayText, accepted);
      await h.chat.regenerateLastMessage();
      await h.settleTurn();
      expect(
        h.chat.messages.last.displayText,
        'Wind rattles the ticket window.',
      );
      expect(h.chat.messages.last.swipes, contains(accepted));
      expect(stream.join(), isNot(contains(rejected)));
      const surviving = 'Wind rattles the ticket window.';
      transport.drafts.addAll([rejected, rejected]);
      await h.chat.regenerateLastMessage();
      await h.settleTurn();
      expect(h.chat.messages.last.displayText, surviving);
      expect(h.chat.messages.last.swipes, contains(accepted));
    },
  );

  test('Scenario edit survives an empty Send retry and reopen', () async {
    final scenario = await addFacilitator();
    await h.chat.setActiveCharacter(scenario);
    final drafting = Completer<void>();
    final finish = Completer<void>();
    final transport = _ContinuationTransport()
      ..drafts.addAll(['You walk into the booth.', ''])
      ..beforeDraft = (attempt) async {
        if (attempt != 2) return;
        drafting.complete();
        await finish.future;
      };
    h.chat.testLlmServiceOverride = transport;
    final session = h.chat.currentSessionId!;
    final turn = h.chat.sendMessage('Start at the station.');
    const edit = 'The ticket booth is closed.';
    try {
      await drafting.future.timeout(const Duration(seconds: 3));
      h.chat.editMessage(h.chat.messages.length - 1, edit);
    } finally {
      finish.complete();
    }
    await turn;
    await h.settleTurn();
    await h.chat.startNewChat();
    await h.chat.loadSession(session);
    expect(h.chat.messages.last.displayText, edit);
  });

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

  test(
    'Scenario Continue screens the fragment before sending or saving it',
    () async {
      final scenario = await addFacilitator();
      await h.chat.setActiveCharacter(scenario);
      const prefix = 'The lamp goes out. The radio crackles.';
      await h.chat.importChatPackage(
        Uint8List.fromList(
          utf8.encode(
            jsonEncode({
              'messages': [
                {
                  'name': 'User',
                  'is_user': true,
                  'mes': 'I call up the stairs.',
                },
                {
                  'name': scenario.name,
                  'is_user': false,
                  'mes': '<think>Private thought</think> $prefix',
                },
              ],
            }),
          ),
        ),
      );
      await h.storage.generationSettings.setOutputSanitizerEnabled(true);
      await h.storage.generationSettings.setOutputSanitizerRules(const [
        OutputSanitizerRule(
          id: 0,
          find: 'second radio',
          replace: 'spare radio',
        ),
        OutputSanitizerRule(id: 1, find: 'The player', replace: 'You'),
      ]);
      const accepted =
          'The keeper says, “Can you hear me?” A spare radio crackles.';
      const declined =
          'You press the volume button, hoping someone is listening.';
      final transport = _ContinuationTransport()
        ..mouth =
            'The keeper says, “Can you hear me?” A second radio crackles. '
            'The player press the volume button, hoping someone is listening.';
      h.chat.testLlmServiceOverride = transport;
      final stream = <String>[];
      final subscription = h.chat.tokenStream.listen(stream.add);
      addTearDown(subscription.cancel);

      await h.chat.continueGeneration();
      await h.settleTurn();

      final messages = transport.request!.openAiMessages;
      expect(messages.map((m) => m['role']), [
        'system',
        'user',
        'assistant',
        'user',
      ]);
      expect(messages[1]['content'], contains('I call up the stairs.'));
      expect(messages[1]['content'], isNot(contains(prefix)));
      expect(messages[2]['content'], prefix);
      expect(
        transport.request!.prompt,
        contains('[Narrator’s reply]\n$prefix'),
      );
      expect(transport.request!.prompt, isNot(contains('Private thought')));
      expect(
        messages.last['content'],
        startsWith('Extend the preceding narrator reply'),
      );
      expect(h.chat.messages.last.displayText, '$prefix $accepted');
      expect(stream.join(), contains(accepted));
      expect(stream.join(), isNot(contains(declined)));
      expect(stream.join(), isNot(contains('The player press')));
      expect(transport.requests, hasLength(1));

      final sessionId = h.chat.currentSessionId!;
      await h.chat.startNewChat();
      await h.chat.loadSession(sessionId);
      expect(h.chat.messages.last.displayText, '$prefix $accepted');

      final savedBody = h.chat.messages.last.text;
      transport.mouth = declined;
      stream.clear();
      await h.chat.continueGeneration();
      await h.settleTurn();
      expect(h.chat.messages.last.text, savedBody);
      expect(stream.join(), isNot(contains(declined)));
      expect(transport.requests, hasLength(3));
      expect(
        h.chat.guestActivityStatus,
        'Continue stopped at the player’s turn.',
      );
      expect(h.chat.castDoor.guests.state.activityAtComposer, isTrue);

      const unfinished = 'A glow seeps through the crack, and the gallery door';
      const combined = '$unfinished creaks open.';
      h.chat.editMessage(h.chat.messages.length - 1, unfinished);
      transport.mouth = '$combined You walk inside.';
      stream.clear();
      await h.chat.continueGeneration();
      await h.settleTurn();
      expect(h.chat.messages.last.displayText, combined);
      expect(stream.join(), isNot(contains('You walk inside.')));

      h.chat.editMessage(h.chat.messages.length - 1, unfinished);
      transport.mouth =
          'glows faintly as if beckoning, drawing your attention away from the map.';
      stream.clear();
      await h.chat.continueGeneration();
      await h.settleTurn();
      const completed = 'glows faintly as if beckoning.';
      expect(h.chat.messages.last.displayText, '$unfinished $completed');
      const cue = 'Finish an unfinished sentence with what its subject does';
      expect(transport.request!.openAiMessages.last['content'], contains(cue));
      expect(transport.request!.prompt, contains(cue));
      expect(stream.join(), contains(completed));
      expect(stream.join(), isNot(contains('drawing your attention')));
      await h.chat.startNewChat();
      await h.chat.loadSession(sessionId);
      expect(h.chat.messages.last.displayText, '$unfinished $completed');

      const speechLead = 'The radio speaks';
      const spoken = ': “Stay where you are.”';
      h.chat.editMessage(h.chat.messages.length - 1, speechLead);
      transport.mouth = '$speechLead$spoken';
      stream.clear();
      await h.chat.continueGeneration();
      await h.settleTurn();
      expect(h.chat.messages.last.displayText, '$speechLead$spoken');
      expect(stream.join(), contains(spoken));
      await h.chat.startNewChat();
      await h.chat.loadSession(sessionId);
      expect(h.chat.messages.last.displayText, '$speechLead$spoken');
    },
  );

  test('Scenario Continue retries a fully rejected draft in place', () async {
    final facilitator = await addFacilitator();
    await h.chat.setActiveCharacter(facilitator);
    final reply = h.chat.messages.last;
    final prefix = reply.displayText;
    final count = h.chat.messages.length;
    const rejected = 'You pick up the radio, convinced someone is listening.';
    const recovered = 'The station clock stutters, then strikes twice.';
    final transport = _ContinuationTransport()
      ..drafts.addAll([rejected, recovered]);
    h.chat.testLlmServiceOverride = transport;
    final stream = <String>[];
    final subscription = h.chat.tokenStream.listen(stream.add);
    addTearDown(subscription.cancel);

    await h.chat.continueGeneration();
    await h.settleTurn();

    expect(transport.requests, hasLength(2));
    final initial = transport.requests.first;
    final retry = transport.requests.last;
    expect(retry.openAiMessages.take(3), initial.openAiMessages.take(3));
    expect(retry.openAiMessages.last['content'], contains('existing object'));
    expect(retry.prompt, contains('existing object'));
    expect(retry.prompt, isNot(contains(rejected)));
    expect(h.chat.messages, hasLength(count));
    expect(h.chat.messages.last, same(reply));
    expect(reply.displayText, '$prefix $recovered');
    expect(stream.join(), contains(recovered));
    expect(stream.join(), isNot(contains(rejected)));
    expect(stream.where((chunk) => chunk == '__DONE__'), hasLength(1));

    final session = h.chat.currentSessionId!;
    await h.chat.startNewChat();
    await h.chat.loadSession(session);
    expect(h.chat.messages.last.displayText, '$prefix $recovered');

    final beforeStop = h.chat.messages.last;
    const cancelled = 'The platform lights go out.';
    transport.drafts.addAll([rejected, cancelled]);
    transport.beforeDraft = (attempt) {
      if (attempt == 4) h.chat.stopGeneration();
    };
    stream.clear();
    await h.chat.continueGeneration();
    await h.settleTurn();
    expect(transport.requests, hasLength(4));
    expect(h.chat.isGenerating, isFalse);
    expect(h.chat.messages, hasLength(count));
    expect(h.chat.messages.last, same(beforeStop));
    expect(beforeStop.displayText, '$prefix $recovered');
    expect(stream.join(), isNot(contains(rejected)));
    expect(stream.join(), isNot(contains(cancelled)));
  });
}
