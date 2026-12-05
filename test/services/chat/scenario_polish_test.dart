// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/continue_glue.dart';
import 'package:front_porch_ai/services/chat/doors/turn/scenario_continue.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/utils/think_tags.dart';
import 'package:front_porch_ai/services/chat/doors/turn/scenario_prompt.dart';
import 'package:front_porch_ai/services/storage/settings/generation_settings.dart';

import '../../../integration_test/support/e2e_sandbox.dart';
import '../../helpers/chat_db_teardown.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'a transcript-only import captures the destination Scenario mode',
    () async {
      final (chat, _, library) = await openIsolatedChat();
      const guidance = 'Ask about the next step.';
      final card = CharacterCard(name: 'Juniper', firstMessage: 'Welcome.')
        ..setScenarioCard(true, guidance);
      await library.addCharacter(card);
      await chat.setActiveCharacter(card);

      final transcript = Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'messages': [
              {'name': 'User', 'is_user': true, 'mes': 'Hello.'},
              {'name': 'Juniper', 'is_user': false, 'mes': 'Please come in.'},
            ],
          }),
        ),
      );
      final result = await chat.importChatPackage(transcript);
      expect(result.fullRestore, isFalse);
      expect(chat.sessionGenSettings.soloScenario?.rules, guidance);

      final imported = chat.currentSessionId!;
      await chat.startNewChat();
      await chat.loadSession(imported);
      expect(chat.sessionGenSettings.soloScenario?.rules, guidance);
      expect(chat.messages.last.displayText, 'Please come in.');
    },
  );

  test(
    'Scenario replaces the stock role and retains explicit prompt sources',
    () async {
      final (chat, storage, _) = await openIsolatedChat();
      final card = CharacterCard(name: 'Night Depot');
      final source = chat.promptAssembler.source;
      expect(
        storage.generationSettings.systemPrompt,
        GenerationSettings.defaultSystemPrompt,
      );
      expect(
        source.resolveOneToOneBase(card),
        GenerationSettings.defaultSystemPrompt,
      );
      expect(source.resolveOneToOneBase(card, scenario: true), isEmpty);

      await storage.generationSettings.setSystemPrompt('User voice.');
      expect(source.resolveOneToOneBase(card, scenario: true), 'User voice.');
      card.systemPrompt = 'Card voice.';
      expect(source.resolveOneToOneBase(card, scenario: true), 'Card voice.');
      chat.sessionGenSettings.systemPromptSource = 'user';
      expect(source.resolveOneToOneBase(card, scenario: true), 'User voice.');
    },
  );

  test(
    'Selecting a Scenario opening preserves prose through session reload',
    () async {
      final (chat, _, library) = await openIsolatedChat();
      final card = CharacterCard(
        name: 'Night Depot',
        firstMessage: 'The lights are on.',
        alternateGreetings: ['Keeper: “Last train.” *The bell rings.*'],
        frontPorchExtensions: FrontPorchExtensions(
          characterEmotion: 'warm',
          greetingSeeds: const [
            GreetingRealismSeed(characterEmotion: 'furious'),
          ],
        ),
      )..setScenarioCard(true, 'Ask where they want to go.');
      await library.addCharacter(card);
      await chat.setActiveCharacter(card);
      final original = chat.currentSessionId!;
      expect(chat.messages.first.isScenarioProse, isTrue);

      await chat.selectGreeting(1);
      expect(chat.messages.first.isScenarioProse, isTrue);
      expect(chat.characterEmotion, isNot('furious'));
      await chat.startNewChat();
      await chat.loadSession(original);
      final opening = chat.messages.first;
      expect(opening.isScenarioProse, isTrue);
      expect(chat.characterEmotion, isNot('furious'));
      expect(opening.displayText, card.alternateGreetings.single);
      expect(opening.toPromptHistoryLine(), startsWith('Narrator: Keeper:'));
    },
  );

  test(
    'Scenario voice excludes thinking split across sentences and chunks',
    () {
      final stream = ScenarioReplyStream(const []);
      final parts = [
        stream.speechText('Door opens. <th'),
        stream.speechText(
          'ink>First private sentence. Second private sentence. </THI',
        ),
        stream.speechText('NK> Keeper: “Go ahead.”'),
        stream.speechText(' <think>Unclosed.', done: true),
      ];
      expect(parts.join(), 'Door opens.  Keeper: “Go ahead.” ');
      expect(
        ScenarioReplyStream(const []).speechText('Look <', done: true),
        'Look <',
      );
    },
  );

  test('Scenario does not promote a thought-only reply to speech', () {
    const thinking = '<think>Consider whether to mention the lantern.</think>';
    expect(
      stripThinkTags(resolveMouthSpeech(thinking, retainThoughts: true)),
      isEmpty,
    );
    expect(
      resolveMouthSpeech(thinking),
      'Consider whether to mention the lantern.',
    );
  });

  test('Scenario sanitizer cannot turn tagged reasoning into prose', () {
    const rules = [
      OutputSanitizerRule(id: 0, find: '<think>', replace: ''),
      OutputSanitizerRule(id: 1, find: '</think>', replace: ''),
      OutputSanitizerRule(id: 2, find: 'lantern', replace: 'lamp'),
    ];
    const thought = '<think>Decide whether to mention the lantern.</think>';
    const moreThought = '<think>Consider where the clock is.</think>';
    expect(sanitizeScenarioReply(thought, rules), thought);
    final mixed = sanitizeScenarioReply(
      '$thought$moreThought The lantern glows.',
      rules,
    );
    expect(mixed, contains(thought));
    expect(mixed, contains(moreThought));
    expect(stripThinkTags(mixed), 'The lamp glows.');
  });

  test('Scenario Continue strips mixed-case thoughts before prose rules', () {
    const rules = [
      OutputSanitizerRule(id: 0, find: '<think>', replace: ''),
      OutputSanitizerRule(id: 1, find: '</think>', replace: ''),
      OutputSanitizerRule(id: 2, find: 'lantern', replace: 'lamp'),
    ];
    const prefix = 'The player waits.';
    const next =
        '<THINK>Consider whether the player has a key.</Think> The lantern glows.';
    final visible = scenarioContinuationProse(next);
    expect(visible, 'The lantern glows.');
    expect(
      glueContinueText(prefix, sanitizeScenarioReply(visible, rules)),
      'The player waits. The lamp glows.',
    );
    expect(scenarioContinuationProse('Visible. <THINK>Unclosed.'), 'Visible.');
  });

  test('Scenario Continue permits NPC dialogue and open questions', () {
    const addition =
        'The keeper calls, “Can you hear me?” A lamp flickers. What do you do?';
    expect(
      preserveScenarioContinueAgency(
        'The clock rings.',
        addition,
        playerName: 'Pat',
      ),
      addition,
    );
  });

  test('Scenario Continue screens across an unfinished reply', () {
    expect(
      preserveScenarioContinueAgency(
        'Rain hits the roof, and you',
        'turn the radio dial.',
        playerName: 'Pat',
      ),
      isEmpty,
    );
    expect(
      preserveScenarioContinueAgency(
        'Rain hits the roof, and the radio',
        'comes to life.',
        playerName: 'Pat',
      ),
      'comes to life.',
    );
  });

  test('Scenario keeps complete NPC dialogue before a rejected action', () {
    expect(
      preserveScenarioContinueAgency(
        '',
        'The guard says, “The door is sealed.” You press the button.',
        playerName: 'Pat',
      ),
      'The guard says, “The door is sealed.”',
    );
  });

  test('Scenario screens named player actions, dialogue and possessions', () {
    for (final text in [
      '“I will leave now,” says Pat.',
      '“Will I leave now?” Pat asks.',
      'With a shrug, Pat leaves.',
      'The map crinkles under Pat’s hand.',
    ]) {
      expect(
        preserveScenarioContinueAgency('', text, playerName: 'Pat'),
        isEmpty,
        reason: text,
      );
    }
  });

  test('Scenario catches new subjects after an unfinished clause', () {
    expect(restartsAfterDanglingClause('They', 'Rain strikes.'), isTrue);
    expect(
      restartsAfterDanglingClause('It doesn’t', 'Their hands move.'),
      isTrue,
    );
    expect(
      restartsAfterDanglingClause('A guard turns,', 'The hand moves.'),
      isTrue,
    );
    expect(
      restartsAfterDanglingClause('When the clock chimes,', 'the door opens.'),
      isFalse,
    );
  });

  test('Scenario Continue completes the object after a trailing article', () {
    const prefix = 'A figure in a soaked coat stands just beyond the';
    final rejected = screenScenarioContinuation(
      prefix,
      'and vanishes into the fog.',
      playerName: 'Pat',
    );
    expect(rejected.text, isEmpty);
    expect(rejected.rejection, ScenarioContinueRejection.sentenceRestart);

    for (final fragment in ['The shadow shifts.', 'or behind the glass.']) {
      expect(
        screenScenarioContinuation(prefix, fragment, playerName: 'Pat').text,
        isEmpty,
        reason: fragment,
      );
    }

    final accepted = screenScenarioContinuation(
      prefix,
      'cracked glass and vanishes into the fog.',
      playerName: 'Pat',
    );
    expect(accepted.rejection, isNull);
    expect(
      glueContinueText(prefix, accepted.text),
      '$prefix cracked glass and vanishes into the fog.',
    );
  });

  test('Scenario Continue rejects independent sentences at a cut-off', () {
    for (final (prefix, newSentence) in [
      ('A figure stands just beyond the', 'Rain strikes the window.'),
      (
        'The guard steps beyond the',
        'Station Keeper waves from the ticket booth.',
      ),
      (
        'The guard steps beyond the',
        'Station Keeper knocks twice on the booth window.',
      ),
      ('A figure stands just beyond the', '**and vanishes into the fog.**'),
      (
        'The lights glowed for those who needed to',
        'Outside, the wind howled.',
      ),
      (
        'A lantern flickers. The signal lamp',
        'The guard reaches for the switch.',
      ),
    ]) {
      final screened = screenScenarioContinuation(
        prefix,
        newSentence,
        playerName: 'Pat',
      );
      expect(screened.text, isEmpty, reason: '$prefix $newSentence');
      expect(screened.rejection, ScenarioContinueRejection.sentenceRestart);
    }
    for (final (prefix, fragment) in [
      ('A figure stands just beyond the', 'North Gate.'),
      ('The guard steps beyond the', 'Station Keeper’s office.'),
      ('The guide turns toward', 'Orion.'),
      ('When the clock chimes,', 'the door opens.'),
    ]) {
      expect(
        screenScenarioContinuation(prefix, fragment, playerName: 'Pat').text,
        fragment,
      );
    }
  });

  test('Scenario Continue completes a subject that ends at its article', () {
    const prefix = 'In the silence after, the';
    final rejected = screenScenarioContinuation(
      prefix,
      'flicker of light in the dark corner of the room.',
      playerName: 'Pat',
    );
    expect(rejected.text, isEmpty);
    expect(rejected.rejection, ScenarioContinueRejection.sentenceRestart);
    const next = 'light flickers again in the dark corner.';
    final accepted = screenScenarioContinuation(
      prefix,
      next,
      playerName: 'Pat',
    );
    expect(accepted.text, next);
    expect(accepted.rejection, isNull);
  });

  test('Scenario drops a quote attributed to the player after it ends', () {
    for (final attribution in [
      'Your voice echoes back into the darkness.',
      'Pat’s whisper carries into the next hall.',
      '\nYour voice echoes through the hall.',
      '\nPat says into the radio.',
      '\nPat’s voice carries into the next hall.',
    ]) {
      const world = 'The radio crackles.';
      expect(
        screenScenarioReply(
          '$world “Hello?” $attribution',
          playerName: 'Pat',
        ).text.trim(),
        world,
      );
      expect(
        screenScenarioContinuation(
          world,
          '“Hello?” $attribution',
          playerName: 'Pat',
        ).text,
        isEmpty,
      );
    }
    const keeper = '“Hello?” The keeper’s voice echoes across the room.';
    expect(screenScenarioReply(keeper, playerName: 'Pat').text, keeper);
  });

  test('Scenario Continue keeps an environmental effect with its subject', () {
    const prefix = 'The radio’s voice stops, replaced by silence so deep it';
    final invalid = screenScenarioContinuation(
      prefix,
      'then turns, steps down onto the wet stone, and vanishes into the flood.',
      playerName: 'Pat',
    );
    expect(invalid.text, isEmpty);
    expect(invalid.rejection, ScenarioContinueRejection.sentenceRestart);
    expect(
      screenScenarioContinuation(prefix, 'shrouds', playerName: 'Pat').text,
      isEmpty,
    );
    const continuation = 'seems to swallow every echo from the landing.';
    final valid = screenScenarioContinuation(
      prefix,
      continuation,
      playerName: 'Pat',
    );
    expect(valid.text, continuation);
    final straightPrefix = prefix.replaceAll('’', "'");
    for (final quoted in [
      '“$prefix $continuation”',
      '"$prefix $continuation"',
      '$straightPrefix $continuation',
    ]) {
      final cleaned = screenScenarioContinuation(
        prefix,
        quoted,
        playerName: 'Pat',
      );
      expect(cleaned.text.trim(), continuation);
    }
    expect(scenarioContinueRequest(prefix), contains('silence'));
    expect(scenarioContinueRetryRequest(prefix), contains('silence'));
  });

  test('Scenario Continue punctuates a complete clause cut at the cap', () {
    const prefix = 'No one answers';
    const continuation =
        'The ladder groans under a sudden shift in the current.';
    final screened = screenScenarioContinuation(
      prefix,
      continuation,
      playerName: 'Pat',
    );
    expect(screened.rejection, isNull);
    expect(screened.text, '. $continuation');
    final unsafe = screenScenarioContinuation(
      prefix,
      'You jump onto the ladder.',
      playerName: 'Pat',
    );
    expect(unsafe.text, isEmpty);
  });

  test('Scenario Continue retries an echo of the complete reply', () {
    const prefix = 'The lantern steadies. Beyond the window, the rain';
    final echo = screenScenarioContinuation(prefix, prefix, playerName: 'Pat');
    expect(echo.text, isEmpty);
    expect(echo.rejection, ScenarioContinueRejection.sentenceRestart);
    final extra = screenScenarioContinuation(
      prefix,
      '$prefix eases into a drizzle.',
      playerName: 'Pat',
    );
    expect(extra.rejection, isNull);
    expect(
      glueContinueText(prefix, extra.text),
      '$prefix eases into a drizzle.',
    );
  });

  test('Scenario screens nested and presupposed player actions', () {
    for (final draft in [
      'The keeper watches as Pat presses the emergency button.',
      'As Pat presses the alarm, the light flashes.',
      'The guard watches Pat press the emergency button.',
      'The service door swings open under a shove from Pat.',
      'Across the platform stands Pat, wrapped in a wool coat.',
      'Why did you open the service door?',
      'What do you see after you opened the service door?',
      'What is happening now that you took the key?',
      '**Pat:** “I open the door.” The hinges complain.',
      '**Pat**: “I open the door.” The hinges complain.',
    ]) {
      expect(
        screenScenarioReply(draft, playerName: 'Pat').text,
        isEmpty,
        reason: draft,
      );
    }
    for (final draft in [
      '“Why did you open the service door?” the keeper asks.',
      'What will you do next?',
      'What will Pat do next?',
      'Parking lights blink above the north entrance.',
      'What might happen if you open the service door?',
      'What do you see after the service door opens?',
      'Did you touch the radio?',
      'The keeper watches the rain.',
    ]) {
      expect(screenScenarioReply(draft, playerName: 'Pat').text, draft);
    }
  });

  test('Scenario keeps a world beat before a modified player attribution', () {
    final screened = screenScenarioContinuation(
      'The radio crackles.',
      'The radio’s static intensifies, seemingly responding to your voice.',
      playerName: 'Pat',
    );
    expect(screened.text, 'The radio’s static intensifies.');
  });

  test('Scenario keeps a world action before a clause about the player', () {
    expect(
      preserveScenarioContinueAgency(
        '',
        'The radio crackles as you call out, “Is anyone there?”',
        playerName: 'Pat',
      ),
      'The radio crackles.',
    );
  });

  test('Scenario Continue leaves an explicit player turn out of the reply', () {
    expect(
      preserveScenarioContinueAgency(
        'The clock rings.',
        'The keeper waits.\nPat [2]: “I open the door.”\nA second bell rings.',
        playerName: 'Pat [2]',
      ).trim(),
      'The keeper waits.',
    );
    expect(
      preserveScenarioContinueAgency(
        'The clock rings.',
        'Pat opens the door.',
        playerName: 'Pat',
      ),
      isEmpty,
    );
  });

  test('Card keeps full rules while the session keeps a bounded snapshot', () {
    final rule = '🧭' * 2000 + 'Ask one question.';
    final card = CharacterCard(name: 'Night Depot')
      ..setScenarioCard(true, rule);
    expect(card.facilitationRules, rule);
    expect(ScenarioCardSnapshot.fromCard(card)!.rules, '🧭' * 2000);
  });

  test('Old Scenario rules survive a saved card edit and a new chat', () async {
    final (chat, _, library) = await openIsolatedChat();
    const firstRules = 'Offer the west platform.';
    const nextRules = 'Offer the east platform.';
    final card = CharacterCard(
      name: 'Night Depot',
      firstMessage: 'The lights are on.',
    )..setScenarioCard(true, firstRules);
    await library.addCharacter(card);
    await chat.setActiveCharacter(card);
    final original = chat.currentSessionId!;
    expect(chat.sessionGenSettings.soloScenario?.rules, firstRules);

    card.setScenarioCard(true, nextRules);
    await library.updateCharacter(card);
    await chat.startNewChat();
    expect(chat.currentSessionId, isNot(original));
    expect(chat.sessionGenSettings.soloScenario?.rules, nextRules);
    await chat.loadSession(original);
    expect(chat.sessionGenSettings.soloScenario?.rules, firstRules);
    expect(chat.messages.first.isScenarioProse, isTrue);
  });
}

Future<(ChatService, StorageService, CharacterRepository)>
openIsolatedChat() async {
  final root = Directory.systemTemp.createTempSync('scenario_polish_');
  final originalPaths = PathProviderPlatform.instance;
  PathProviderPlatform.instance = SandboxPathProvider(root.path);
  SharedPreferences.setMockInitialValues({
    'update_auto_check': false,
    'import_llmerta_porch_memories': false,
    'realism_default': false,
    'journal_enabled': false,
    'passage_of_time_default': false,
  });
  final db = AppDatabase.forTesting(sameIsolate: true);
  final storage = StorageService();
  await storage.initialized;
  final library = CharacterRepository(db, storage);
  final chat =
      ChatService(
          KoboldService(storage),
          UserPersonaService(db),
          storage,
          WorldRepository(storage, db),
        )
        ..setDatabase(db)
        ..setCharacterRepository(library);
  addTearDown(() async {
    await disposeChatThenCloseDb(chat, db);
    PathProviderPlatform.instance = originalPaths;
    await root.delete(recursive: true);
  });
  return (chat, storage, library);
}
