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
              body.contains('Continue the preceding reply')) {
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

  test('Scenario edit survives an in-flight Continue and reopen', () async {
    final scenario = await addFacilitator();
    await h.chat.setActiveCharacter(scenario);
    final reply = h.chat.messages.last;
    final count = h.chat.messages.length;
    final session = h.chat.currentSessionId!;
    final drafting = Completer<void>();
    final finish = Completer<void>();
    const stale = 'The attendant reaches for your ticket.';
    final transport = _ContinuationTransport()
      ..mouth = stale
      ..beforeDraft = (_) async {
        drafting.complete();
        await finish.future;
      };
    h.chat.testLlmServiceOverride = transport;
    final stream = <String>[];
    final subscription = h.chat.tokenStream.listen(stream.add);
    addTearDown(subscription.cancel);
    final turn = h.chat.continueGeneration();
    const edit = 'The old sign falls. A painted arrow points east.';
    try {
      await drafting.future.timeout(const Duration(seconds: 3));
      h.chat.editMessage(h.chat.messages.length - 1, edit);
    } finally {
      finish.complete();
    }
    await turn;
    await h.settleTurn();
    expect(transport.requests, hasLength(1));
    expect(h.chat.messages, hasLength(count));
    expect(h.chat.messages.last, same(reply));
    expect(stream.where((chunk) => chunk == '__DONE__'), hasLength(1));
    expect(stream.join(), isNot(contains(stale)));
    await h.chat.startNewChat();
    await h.chat.loadSession(session);
    expect(h.chat.messages.last.displayText, edit);
  });

  test('Scenario edit survives an in-flight Send and reopen', () async {
    final scenario = await addFacilitator();
    await h.chat.setActiveCharacter(scenario);
    final drafting = Completer<void>();
    final finish = Completer<void>();
    final transport = _ContinuationTransport()
      ..mouth = 'The attendant waits by the booth.'
      ..beforeDraft = (_) async {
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

  test(
    'Scenario sends, regenerates, and saves the whole NPC interaction',
    () async {
      final scenario = await addFacilitator();
      await h.chat.setActiveCharacter(scenario);
      const narration =
          'The attendant smiles at you. The guard offers you a key. '
          'The bell rings twice.';
      const alternative =
          'The guard sets your key down. You reach for it. The bell rings again.';
      final transport = _ContinuationTransport()
        ..drafts.addAll([narration, alternative]);
      h.chat.testLlmServiceOverride = transport;
      final tokens = <String>[];
      final subscription = h.chat.tokenStream.listen(tokens.add);
      addTearDown(subscription.cancel);

      await h.chat.sendMessage('I ask about the locked door.');
      await h.settleTurn();

      expect(transport.requests, hasLength(1));
      expect(tokens.where((token) => token != '__DONE__').join(), narration);
      expect(h.chat.messages.last.displayText, narration);
      expect(
        transport.request!.systemPrompt!.trim(),
        'Facilitation rules: Leave the next move open.',
      );

      tokens.clear();
      await h.chat.regenerateLastMessage();
      await h.settleTurn();
      expect(transport.requests, hasLength(2));
      expect(tokens.where((token) => token != '__DONE__').join(), alternative);
      expect(h.chat.messages.last.displayText, alternative);
      expect(
        h.chat.messages.last.swipes,
        containsAll([narration, alternative]),
      );

      final session = h.chat.currentSessionId!;
      await h.chat.startNewChat();
      await h.chat.loadSession(session);
      expect(h.chat.messages.last.displayText, alternative);
      final index = h.chat.messages.length - 1;
      await h.chat.swipeMessage(index, -1);
      expect(h.chat.messages.last.displayText, narration);
      await h.chat.deleteMessage(index);
      expect(h.chat.messages.last.isUser, isTrue);
    },
  );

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
    'Scenario host gets guest context without hidden role directions',
    () async {
      final scenario = await addFacilitator();
      final guest = needsCard('Ticket Agent');
      await h.repo.addCharacter(guest);
      await h.chat.setActiveCharacter(scenario);
      final transport = _ContinuationTransport()
        ..mouth = 'The ticket agent offers you a key.';
      h.chat.testLlmServiceOverride = transport;
      await h.chat.joinSceneGuest(guest);
      await h.settleTurn();
      expect(h.chat.cast.map((member) => member.name), contains(guest.name));

      transport.requests.clear();
      final beforeSend = h.chat.messages.length;
      h.chat.queueSpeaker(scenario);
      await h.chat.sendMessage('I ask about the locked door.');
      await h.settleTurn();

      final hostRequest = transport.requests.singleWhere(
        (request) =>
            request.systemPrompt?.contains(
              'Facilitation rules: Leave the next move open.',
            ) ??
            false,
      );
      final prompt = hostRequest.prompt;
      final reply = h.chat.messages
          .skip(beforeSend)
          .singleWhere((message) => message.isScenarioProse);
      expect(reply.sender, scenario.name);
      expect(reply.displayText, 'The ticket agent offers you a key.');
      expect(prompt, contains('Also present: Ticket Agent.'));
      expect(prompt, isNot(contains('Stay entirely as Night Depot')));
      expect(prompt, isNot(contains('own brief reaction')));
    },
  );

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
    const scene = 'The attendant waves to you. The timetable lights up.';
    h.chat.testLlmServiceOverride = _ContinuationTransport()..mouth = scene;
    await h.chat.sendMessage('I wait for the timetable to light up.');
    await h.settleTurn();
    expect(h.chat.messages.last.sender, scenario.name);
    expect(h.chat.messages.last.isScenarioProse, isTrue);
    expect(h.chat.messages.last.displayText, scene);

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

  test('Scenario Continue publishes and saves all visible new prose', () async {
    final scenario = await addFacilitator();
    await h.chat.setActiveCharacter(scenario);
    const prefix = 'The lamp goes out. The radio crackles.';
    await h.chat.importChatPackage(
      Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'messages': [
              {'name': 'User', 'is_user': true, 'mes': 'I call up the stairs.'},
              {
                'name': scenario.name,
                'is_user': false,
                'mes':
                    'The lamp <think>Saved thought</think> goes out. '
                    'The radio crackles.',
              },
            ],
          }),
        ),
      ),
    );
    await h.storage.generationSettings.setOutputSanitizerEnabled(true);
    await h.storage.generationSettings.setOutputSanitizerRules(const [
      OutputSanitizerRule(id: 0, find: 'second radio', replace: 'spare radio'),
    ]);
    const visible =
        'The keeper smiles at you. A spare radio crackles. You turn to listen.';
    final transport = _ContinuationTransport()
      ..mouth =
          '<THINK>Draft thought.</THINK> $prefix The keeper smiles at you. '
          'A second radio crackles. You turn to listen.';
    h.chat.testLlmServiceOverride = transport;
    final stream = <String>[];
    final speech = <String>[];
    final tokensSub = h.chat.tokenStream.listen(stream.add);
    final speechSub = h.chat.sentenceStream.listen(speech.add);
    addTearDown(tokensSub.cancel);
    addTearDown(speechSub.cancel);

    await h.chat.continueGeneration();
    await h.settleTurn();

    final request = transport.requests.single;
    final messages = request.openAiMessages;
    expect(messages.map((m) => m['role']), [
      'system',
      'user',
      'assistant',
      'user',
    ]);
    expect(messages[1]['content'], contains('I call up the stairs.'));
    expect(messages[1]['content'], isNot(contains(prefix)));
    expect(messages[2]['content'], prefix);
    expect(request.prompt, contains('[Narrator’s reply]\n$prefix'));
    expect(request.prompt, isNot(contains('Saved thought')));
    expect(
      messages.last['content'],
      'Continue the preceding reply. Return only new text.',
    );
    expect(h.chat.messages.last.displayText, '$prefix $visible');
    expect(stream.where((token) => token != '__DONE__').join().trim(), visible);
    expect(speech.where((s) => s != '__DONE__').join(' '), visible);
    expect(h.chat.messages.last.text, isNot(contains('Draft thought')));

    final session = h.chat.currentSessionId!;
    await h.chat.startNewChat();
    await h.chat.loadSession(session);
    expect(h.chat.messages.last.displayText, '$prefix $visible');
  });

  test('a cancelled Scenario Continue leaves the saved reply intact', () async {
    final scenario = await addFacilitator();
    await h.chat.setActiveCharacter(scenario);
    final original = h.chat.messages.last;
    final prefix = original.displayText;
    final count = h.chat.messages.length;
    final transport = _ContinuationTransport()
      ..mouth = 'The attendant hands you a ticket.'
      ..beforeDraft = (_) => h.chat.stopGeneration();
    h.chat.testLlmServiceOverride = transport;

    await h.chat.continueGeneration();
    await h.settleTurn();

    expect(transport.requests, hasLength(1));
    expect(h.chat.isGenerating, isFalse);
    expect(h.chat.messages, hasLength(count));
    expect(h.chat.messages.last, same(original));
    expect(original.displayText, prefix);
  });

  test('Scenario Continue joins closing punctuation without an echo', () async {
    final scenario = await addFacilitator();
    await h.chat.setActiveCharacter(scenario);
    final index = h.chat.messages.length - 1;
    final reply = h.chat.messages.last;
    final transport = _ContinuationTransport();
    h.chat.testLlmServiceOverride = transport;

    for (final (prefix, fragment) in [
      (
        'The guard asks, “Have you seen the owl?',
        '” The keeper shakes her head.',
      ),
      ('待って', '。扉が閉まる。'),
      ('待って。', '扉が閉まる。'),
    ]) {
      h.chat.editMessage(index, prefix);
      transport.mouth = '$prefix$fragment';
      await h.chat.continueGeneration();
      await h.settleTurn();
      expect(h.chat.messages.last, same(reply));
      expect(reply.displayText, '$prefix$fragment');
    }
    expect(transport.requests, hasLength(3));
  });
}
