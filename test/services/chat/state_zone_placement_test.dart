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
import 'package:front_porch_ai/services/chat/prompt_injection/prompt_injection.dart';
import 'package:front_porch_ai/services/services.dart';

import '../../../integration_test/support/fake_backend.dart';
import '../../helpers/chat_db_teardown.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _setupPathProviderMock();

  group('recap is scoped to the past, not stamped as stale', () {
    const recap = 'They met on the porch.';

    test('the head puts the recap in the past', () {
      expect(
        buildRecapBlock(recap: recap),
        '\n[Earlier in this story (a recap for memory; not new prose — do not '
        'continue or restate it): They met on the porch.]\n',
      );
    });

    test('nothing in it invites a comparison against the transcript', () {
      final block = buildRecapBlock(recap: recap);
      for (final tell in const [
        'moved on',
        'since it was written',
        'out of date',
        'stale',
        'behind',
        'conversation',
        'transcript',
        'above',
        'below',
      ]) {
        expect(
          block.toLowerCase(),
          isNot(contains(tell)),
          reason: '"$tell" re-opens the recap-vs-transcript comparison',
        );
      }
    });

    test('carries no counter — the bytes move only when the recap does', () {
      final block = buildRecapBlock(recap: recap);
      expect(RegExp(r'\d').hasMatch(block), isFalse);
      expect(buildRecapBlock(recap: recap), block);
    });

    test('keeps the anti-echo guard — load-bearing after the transcript', () {
      expect(buildRecapBlock(recap: recap), contains('not new prose — do not continue or restate it'));
    });

    test('says nothing at all when there is no recap', () {
      expect(buildRecapBlock(recap: ''), '');
    });

    test('opens with its own separator so it cannot glue to the block above', () {
      expect(buildRecapBlock(recap: recap), startsWith('\n['));
    });
  });

  group('state zone frame', () {
    final frame = buildStateZoneFrame(userName: 'Linus', characterName: 'Malumbra');

    test('attributes the zone to the app, not to the human', () {
      expect(frame, contains('written by the app'));
      expect(frame, contains('Linus did not type them'));
      expect(frame, contains('nothing here needs a reply'));
    });

    test('gives EVENTS to the transcript', () {
      expect(
        frame,
        contains(
          'where these notes disagree with it about events the conversation '
          'is right',
        ),
      );
    });

    test('gives FEELINGS to the notes — so it cannot contradict the Journal\'s '
        'own "truer guide" frame', () {
      expect(frame, contains('on feelings and inner state'));
      expect(frame, contains('the notes are the truer guide'));
    });

    test('states the precedence rule exactly once', () {
      expect('conversation is right'.allMatches(frame).length, 1);
      expect('truer guide'.allMatches(frame).length, 1);
    });

    test('names the KINDS it covers, so it never claims the author-directive '
        'blocks that render between the zone\'s two runs', () {
      expect(frame, contains('what has happened'));
      expect(frame, contains('how Malumbra feels and how they are right now'));
      expect(frame, contains('what they are working toward'));
      expect(frame, contains('where they are'));
      expect(frame.toLowerCase(), isNot(contains('everything below')));
    });

    test('opens with its own separator so it cannot glue to the last line', () {
      expect(frame, startsWith('\n['));
    });

    test('is pronoun-free apart from the ungendered "they" (§3 policy)', () {
      expect(frame.toLowerCase(), isNot(contains(' she ')));
      expect(frame.toLowerCase(), isNot(contains(' he ')));
      expect(frame.toLowerCase(), isNot(contains(' her ')));
      expect(frame.toLowerCase(), isNot(contains(' his ')));
    });

    test('falls back to generic nouns rather than emitting a blank name', () {
      final f = buildStateZoneFrame(userName: '  ', characterName: '');
      expect(f, contains('the user did not type them'));
      expect(f, contains('how the character feels'));
    });
  });

  group('objective step staleness hedge', () {
    AuthorNoteBuilder builderFor(List<Map<String, dynamic>> tasks) => AuthorNoteBuilder(
      getActiveObjectives: () => [
        {'objective': 'Reach the sentinel', 'injectionDepth': 4, 'isPrimary': true},
      ],
      getPrimaryObjective: () => {'objective': 'Reach the sentinel', 'injectionDepth': 4, 'isPrimary': true},
      tasksForObjective: (_) => tasks,
      getSecondaryObjectives: () => const [],
    );

    test('a named step is said plainly, with no "tracking lags" hedge', () {
      final txt = builderFor([
        {'description': 'Kneel before the sentinel', 'completed': false},
      ]).buildObjectiveInjection();
      expect(txt, contains('Next: Kneel before the sentinel'));
      expect(txt, isNot(contains('Progress is tracked')));
      expect(txt, isNot(contains('actively drive')));
    });

    test('an objective with no step at all is still named', () {
      final txt = builderFor(const []).buildObjectiveInjection();
      expect(txt, contains('[Story direction: Reach the sentinel.]'));
      expect(txt, isNot(contains('Progress is tracked')));
    });
  });

  test('END TO END: the whole state zone rides the USER turn after the '
      'transcript, behind one frame', () async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({'update_auto_check': false, 'realism_default': false});
    final backend = await FakeBackendServer.start(replyPieces: ['The sentinel does not move.']);
    final llm = OpenRouterService(apiUrl: '${backend.baseUrl}/v1', modelName: 'smoke-model');
    final db = AppDatabase.forTesting();
    final storage = StorageService();
    final chat = ChatService(KoboldService(storage), UserPersonaService(db), storage, WorldRepository(storage, db))
      ..setDatabase(db)
      ..testLlmServiceOverride = llm;
    addTearDown(() async {
      await disposeChatThenCloseDb(chat, db);
      await backend.close();
    });
    await chat.setActiveCharacter(
      CharacterCard(
        name: 'Malumbra',
        description: 'Exists only inside the state-zone placement test.',
        firstMessage: 'The hall is cold.',
        frontPorchExtensions: FrontPorchExtensions(
          realismEnabled: false,
          needsSimEnabled: false,
          chaosModeEnabled: false,
          likes: const ['thunderstorms'],
        ),
      )..dbId = 'char-statezone',
    );
    chat.setSummary('The sentinel knelt at the threshold.');

    await chat.sendMessage('And then what happened?');

    final messages = (jsonDecode(backend.lastChatBody) as Map)['messages'] as List;
    expect(messages.length, 2, reason: 'exactly two messages on the wire');
    expect(messages.first['role'], 'system');
    expect(messages.last['role'], 'user');
    final system = messages.first['content'] as String;
    final user = messages.last['content'] as String;

    expect(user, contains('drawn to thunderstorms'));
    expect(system, isNot(contains('drawn to thunderstorms')));
    expect(system, isNot(contains('The sentinel knelt at the threshold.')));

    expect(user, contains('And then what happened?'));
    expect(user, contains('<START>'));
    expect(system, contains('Malumbra\'s Persona'));
    expect(system, isNot(contains('And then what happened?')));

    expect(system, isNot(contains('Story state —')));
    expect('Story state —'.allMatches(user).length, 1);
    expect(
      user.indexOf('The hall is cold.'),
      lessThan(user.indexOf('Story state —')),
      reason: 'the frame must come after the transcript it defers to',
    );
    expect(
      user,
      isNot(contains('Earlier in this story')),
      reason:
          'nothing was dropped, so the recap can only duplicate the '
          'transcript — it must not be injected',
    );
    expect(
      user.indexOf('Story state —'),
      lessThan(user.indexOf('drawn to thunderstorms')),
      reason: 'and the character-state block, the zone\'s last member',
    );

    await chat.continueGeneration();
    final contUser = (jsonDecode(backend.lastChatBody) as Map)['messages'].last['content'] as String;
    expect(contUser, isNot(contains('drawn to thunderstorms')));
    expect(contUser, isNot(contains('The sentinel knelt at the threshold.')));
    expect(contUser, isNot(contains('Earlier in this story')));
    expect(
      contUser,
      isNot(contains('Story state —')),
      reason: 'the strip emptied the zone, so the frame introduces nothing',
    );
  });

  test('END TO END: the latest beat renders after the state zone, last before '
      'the speaker — on send, the next send, regenerate and Continue', () async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({'update_auto_check': false, 'realism_default': false});
    final backend = await FakeBackendServer.start(replyPieces: ['The sentinel does not move.']);
    final llm = OpenRouterService(apiUrl: '${backend.baseUrl}/v1', modelName: 'smoke-model');
    final db = AppDatabase.forTesting();
    final storage = StorageService();
    final chat = ChatService(KoboldService(storage), UserPersonaService(db), storage, WorldRepository(storage, db))
      ..setDatabase(db)
      ..testLlmServiceOverride = llm;
    addTearDown(() async {
      await disposeChatThenCloseDb(chat, db);
      await backend.close();
    });
    await chat.setActiveCharacter(
      CharacterCard(
        name: 'Malumbra',
        description: 'Exists only inside the latest-beat placement test.',
        firstMessage: 'The hall is cold.',
        frontPorchExtensions: FrontPorchExtensions(
          realismEnabled: false,
          needsSimEnabled: false,
          chaosModeEnabled: false,
          likes: const ['thunderstorms'],
        ),
      )..dbId = 'char-latestbeat',
    );
    String userTurn() => ((jsonDecode(backend.lastChatBody) as Map)['messages'] as List).last['content'] as String;
    const first = 'Where does the sentinel look?';
    const second = 'What happens at dawn?';

    await chat.sendMessage(first);
    var user = userTurn();
    expect(
      user.indexOf('The hall is cold.'),
      lessThan(user.indexOf('Story state —')),
      reason: 'the transcript still opens the user turn, ahead of the zone',
    );
    expect(
      user.indexOf('drawn to thunderstorms'),
      lessThan(user.indexOf(first)),
      reason: 'the newest line comes after the zone\'s last member',
    );
    expect(user, endsWith('$first\nMalumbra:'));
    expect(first.allMatches(user).length, 1, reason: 'moved, not copied');

    await chat.sendMessage(second);
    user = userTurn();
    expect(user.indexOf(first), lessThan(user.indexOf('Story state —')));
    expect(user, endsWith('$second\nMalumbra:'));
    expect(second.allMatches(user).length, 1);

    await chat.regenerateLastMessage();
    user = userTurn();
    expect(user, endsWith('$second\nMalumbra:'));
    expect(second.allMatches(user).length, 1);

    await chat.continueGeneration();
    user = userTurn();
    expect(user.indexOf(first), lessThan(user.indexOf(second)));
    expect(user.indexOf(second), lessThan(user.indexOf('[CRITICAL RULE')));
    expect(second.allMatches(user).length, 1);
  });

  test('END TO END: a goal the character keeps pushing past the user rests, '
      'regen agrees, and the user raising it brings it back', () async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({'update_auto_check': false, 'realism_default': false});
    final backend = await FakeBackendServer.start(replyPieces: ['We must find the lighthouse keeper.']);
    final db = AppDatabase.forTesting();
    final storage = StorageService();
    final chat = ChatService(KoboldService(storage), UserPersonaService(db), storage, WorldRepository(storage, db))
      ..setDatabase(db)
      ..testLlmServiceOverride = OpenRouterService(apiUrl: '${backend.baseUrl}/v1', modelName: 'smoke-model');
    addTearDown(() async {
      await disposeChatThenCloseDb(chat, db);
      await backend.close();
    });
    await chat.setActiveCharacter(
      CharacterCard(
        name: 'Malumbra',
        description: 'Exists only inside the goal fixation test.',
        firstMessage: 'The hall is cold.',
        frontPorchExtensions: FrontPorchExtensions(
          realismEnabled: false,
          needsSimEnabled: false,
          chaosModeEnabled: false,
        ),
      )..dbId = 'char-fixation',
    );
    await chat.setObjective('find the lighthouse keeper');
    const goalLine = 'Story direction: find the lighthouse keeper.';
    String userTurn() => ((jsonDecode(backend.lastChatBody) as Map)['messages'] as List).last['content'] as String;

    for (final line in ['Dinner?', 'The soup is great.', 'Try the bread.']) {
      await chat.sendMessage(line);
      expect(userTurn(), contains(goalLine), reason: 'before the run: $line');
    }
    await chat.sendMessage('So, dessert?');
    expect(userTurn(), isNot(contains('lighthouse keeper.]')));
    expect(userTurn(), isNot(contains(goalLine)));

    await chat.regenerateLastMessage();
    expect(userTurn(), isNot(contains(goalLine)), reason: 'regen agrees');

    await chat.sendMessage('Fine, where is this keeper?');
    expect(userTurn(), contains(goalLine));
  });
}
