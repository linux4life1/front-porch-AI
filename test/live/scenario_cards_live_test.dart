// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

@Tags(['kobold_live'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/facade/character/character_card_edits.dart';

import '../../integration_test/support/e2e_sandbox.dart';
import '../helpers/chat_db_teardown.dart';
import 'live_engine.dart';

class _ObservedLiveBackend extends OpenRouterService {
  _ObservedLiveBackend({required super.apiUrl})
    : super(modelName: 'qwen-local-scenario-test');

  List<StringBuffer>? continuationAttempts;
  String? syntheticFirstDraft;

  @override
  Stream<String> generateStream(
    GenerationParams params, {
    int payloadRetries = 0,
  }) async* {
    final attempts = continuationAttempts;
    final draft = attempts == null ? null : StringBuffer();
    if (draft != null) attempts!.add(draft);
    if (syntheticFirstDraft case final forced?) {
      syntheticFirstDraft = null;
      draft?.write(forced);
      yield forced;
      return;
    }
    await for (final chunk in super.generateStream(
      params,
      payloadRetries: payloadRetries,
    )) {
      draft?.write(chunk);
      yield chunk;
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Scenario carries its facilitator role through send, Continue and regen',
    () async {
      HttpOverrides.global = null;
      final root = await Directory.systemTemp.createTemp('fpai_live_scenario_');
      final originalPaths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = SandboxPathProvider(root.path);
      SharedPreferences.setMockInitialValues({
        'update_auto_check': false,
        'import_llmerta_porch_memories': false,
        'realism_default': false,
        'passage_of_time_default': false,
        'pockets_enabled': false,
        'journal_enabled': false,
      });
      addTearDown(() async {
        PathProviderPlatform.instance = originalPaths;
        await root.delete(recursive: true);
      });

      final port = await freePort();
      final engine = await LiveEngine.start(
        await copyEngineInto(Directory('${root.path}/engine')),
        [
          '--model',
          liveEngineModel,
          '--port',
          '$port',
          '--host',
          '127.0.0.1',
          '--usecpu',
          '--threads',
          '4',
          '--contextsize',
          '4096',
          '--quiet',
        ],
      );
      addTearDown(() async {
        engine.process.kill();
        await engine.process.exitCode;
      });
      await waitForLiveModel(port);
      final storage = StorageService();
      await storage.initialized;
      final db = AppDatabase.forTesting();
      final receiver = 'http://127.0.0.1:$port';
      final library = CharacterRepository(db, storage);
      final groups = GroupChatRepository(storage, db);
      final backend = _ObservedLiveBackend(apiUrl: '$receiver/v1');
      final chat =
          ChatService(
              KoboldService(storage)..setBaseUrl(receiver),
              UserPersonaService(db),
              storage,
              WorldRepository(storage, db),
            )
            ..setDatabase(db)
            ..setCharacterRepository(library)
            ..setGroupChatRepository(groups)
            ..testLlmServiceOverride = backend;
      addTearDown(() => disposeChatThenCloseDb(chat, db));

      Future<List<StringBuffer>> observeDrafts(
        String label,
        Future<void> Function() run,
      ) async {
        final attempts = backend.continuationAttempts = [];
        try {
          await run();
        } finally {
          backend.continuationAttempts = null;
        }
        for (final (index, draft) in attempts.indexed) {
          print('Synthetic $label attempt ${index + 1}: $draft');
        }
        return attempts;
      }

      var extended = 0;
      Future<int> sampleContinue(
        String label, {
        bool mustAppend = false,
      }) async {
        final reply = chat.messages.last;
        final prefix = reply.displayText.trim();
        final count = chat.messages.length;
        final attempts = await observeDrafts(
          '$label Continue',
          chat.continueGeneration,
        );
        expect(attempts, isNotEmpty);
        expect(attempts.length, lessThanOrEqualTo(2));
        expect(attempts.last.toString().trim(), isNotEmpty);
        expect(chat.messages, hasLength(count));
        expect(chat.messages.last, same(reply));
        expect(reply.isScenarioProse, isTrue);
        expect(reply.displayText.trim(), startsWith(prefix));
        final added = reply.displayText.trim().substring(prefix.length).trim();
        expect(added, isNot(startsWith(prefix)));
        if (added.isNotEmpty) extended++;
        print('Synthetic $label Continue committed: $added');
        if (mustAppend) {
          expect(added, isNotEmpty, reason: '$label must extend the scene.');
        }
        expect(
          added,
          isNot(
            matches(
              RegExp(
                r'(^|[.!?]\s+|\n)\*?(?:You (?:press|hold|call|shout|whisper|step|walk|feel|decide)|Your (?:voice|thoughts))\b',
              ),
            ),
          ),
        );
        return attempts.length;
      }

      final observatory =
          CharacterCard(
            name: 'Flooded Observatory',
            scenario: 'A flooded observatory has a radio on its landing.',
            firstMessage:
                'Water reaches the first stair. You see the radio and a ladder.',
          )..setScenarioCard(
            true,
            'Describe consequences, then let the player choose.',
          );
      expect(
        await persistCharacterCard(library, storage, observatory),
        isNotNull,
      );
      await chat.setActiveCharacter(observatory);
      chat.sessionGenSettings = ChatGenerationSettings(
        maxLength: 150,
        temperature: 0.2,
      );
      expect(chat.messages.last.isScenarioProse, isTrue);

      await observeDrafts(
        'observatory Send',
        () => chat.sendMessage(
          'I call up the stairs to see if anyone can hear me.',
        ),
      );
      final first = chat.messages.last;
      final firstBody = first.displayText.trim();
      expect(firstBody, isNotEmpty);
      expect(first.isScenarioProse, isTrue);
      expect(first.sender, observatory.name);
      expect(
        chat.lastPromptSections.values.join('\n'),
        contains('Facilitate the scenario'),
      );
      expect(
        chat.lastPromptSections.values.join('\n'),
        contains(observatory.scenario),
      );
      print('Synthetic observatory prompt:');
      for (final entry in chat.lastPromptSections.entries) {
        if (entry.value.trim().isNotEmpty) {
          print('[${entry.key}] ${entry.value}');
        }
      }
      print('Synthetic observatory reply: $firstBody');

      // A natural reply can be capped mid-word. The service may preserve it
      // if both drafts fail screening. The fixed prefixes below must extend.
      await sampleContinue('observatory');
      const unfinishedObservatory =
          'A figure in a soaked coat stands just beyond the';
      chat.editMessage(chat.messages.length - 1, unfinishedObservatory);
      // The rejected draft is synthetic. The retry completes the original
      // unfinished sentence through the real backend.
      backend.syntheticFirstDraft =
          'You press the radio button, hoping someone will answer.';
      expect(
        await sampleContinue(
          'observatory with injected rejection',
          mustAppend: true,
        ),
        2,
      );
      final completed = chat.messages.last.displayText;
      expect(
        completed.substring(unfinishedObservatory.length).trim(),
        isNot(
          matches(RegExp(r'^(?:a|an|the|and|or|but)\b', caseSensitive: false)),
        ),
      );

      const environmentalEffect =
          'The radio’s voice stops, replaced by silence so deep it';
      chat.editMessage(chat.messages.length - 1, environmentalEffect);
      backend.syntheticFirstDraft =
          'then turns, steps down onto the wet stone, and vanishes into the flood.';
      expect(
        await sampleContinue(
          'observatory environmental effect',
          mustAppend: true,
        ),
        2,
      );

      await observeDrafts('observatory Regenerate', chat.regenerateLastMessage);
      final regenerated = chat.messages.last;
      expect(regenerated.isScenarioProse, isTrue);
      expect(regenerated.swipes.length, greaterThan(1));
      expect(regenerated.displayText.trim(), isNotEmpty);
      print('Synthetic regenerated reply: ${regenerated.displayText.trim()}');
      expect(
        chat.lastPromptSections.values.join('\n'),
        contains('Facilitate the scenario'),
      );
      await chat.swipeMessage(chat.messages.length - 1, -1);
      expect(chat.messages.last.isScenarioProse, isTrue);

      final countBeforeDraft = chat.messages.length;
      String userDraft = '';
      await chat.impersonateUser(onToken: (text) => userDraft = text);
      expect(userDraft.trim(), isNotEmpty);
      expect(chat.messages.length, countBeforeDraft);
      chat.editMessage(
        chat.messages.length - 1,
        'A count of three taps echoes from above.',
      );
      expect(chat.messages.last.isScenarioProse, isTrue);
      await chat.deleteMessage(chat.messages.length - 1);
      expect(chat.messages.last.isUser, isTrue);

      final blankSetting =
          CharacterCard(
            name: 'Crossroads Dispatch',
            firstMessage:
                'What terrain would you like this journey to take place in?',
          )..setScenarioCard(
            true,
            'Find out the setting before introducing the scene.',
          );
      expect(
        await persistCharacterCard(library, storage, blankSetting),
        isNotNull,
      );
      await chat.setActiveCharacter(blankSetting);
      chat.sessionGenSettings = ChatGenerationSettings(
        maxLength: 150,
        temperature: 0.2,
      );
      await observeDrafts(
        'open-setting Send',
        () =>
            chat.sendMessage('Start at a snowy mountain station, after dark.'),
      );
      final answer = chat.messages.last;
      expect(answer.isScenarioProse, isTrue);
      expect(answer.displayText.trim(), isNotEmpty);
      expect(
        chat.lastPromptSections.values.join('\n'),
        contains('snowy mountain station'),
      );
      print('Synthetic choose-a-setting reply: ${answer.displayText.trim()}');

      final lookout = CharacterCard(
        name: 'Lookout',
        description: 'A station attendant waiting for the last train.',
      );
      expect(await persistCharacterCard(library, storage, lookout), isNotNull);
      final group = await chat.forkToGroupChat(
        [lookout],
        groups,
        groupName: 'Last Train',
        scenario: 'A snowy mountain station, after dark.',
      );
      expect(group, isNotNull);
      final host = chat.groupCharacters.firstWhere(
        (member) => member.name == blankSetting.name,
      );
      final ordinary = chat.groupCharacters.firstWhere(
        (member) => member.name == lookout.name,
      );
      chat.sessionGenSettings = ChatGenerationSettings(
        maxLength: 150,
        temperature: 0.2,
      );
      chat.queueSpeaker(host);
      await chat.sendMessage('I wait next to the ticket booth and listen.');
      expect(chat.messages.last.sender, host.name);
      expect(chat.messages.last.isScenarioProse, isTrue);
      print(
        'Synthetic group facilitator reply: ${chat.messages.last.displayText.trim()}',
      );
      expect(
        chat.lastPromptSections.values.join(' '),
        contains('Other named chat participants'),
      );
      await sampleContinue('mixed-group station');
      chat.queueSpeaker(ordinary);
      await chat.sendMessage('Is this where I catch the last train?');
      expect(chat.messages.last.sender, ordinary.name);
      expect(chat.messages.last.isScenarioProse, isFalse);
      expect(
        chat.lastPromptSections.values.join(' '),
        isNot(contains('Facilitate the scenario')),
      );
      expect(await chat.removeCharacterFromGroup(ordinary, groups), isTrue);
      expect(chat.activeCharacter?.dbId, blankSetting.dbId);
      expect(
        chat.sessionGenSettings.soloScenario?.rules,
        blankSetting.facilitationRules,
      );

      final museum = CharacterCard(
        name: 'After Closing',
        scenario: 'A museum after closing during a blackout.',
        firstMessage: 'Emergency lamps glow along the gallery walls.',
      )..setScenarioCard(true, 'Describe only what happens in the museum.');
      expect(await persistCharacterCard(library, storage, museum), isNotNull);
      await chat.setActiveCharacter(museum);
      chat.sessionGenSettings = ChatGenerationSettings(
        maxLength: 150,
        temperature: 0.2,
      );
      await chat.sendMessage('I stay by the map and call out for the guard.');
      final museumReply = chat.messages.last;
      expect(museumReply.isScenarioProse, isTrue);
      expect(museumReply.sender, museum.name);
      expect(museumReply.displayText.trim(), isNotEmpty);
      print('Synthetic museum reply: ${museumReply.displayText.trim()}');
      chat.editMessage(
        chat.messages.length - 1,
        'A glow seeps through the crack, and the gallery door',
      );
      await sampleContinue('unfinished museum reply', mustAppend: true);
      expect(
        extended,
        greaterThan(0),
        reason: 'Continue must append usable prose.',
      );
    },
    skip: liveEngineSkip,
    timeout: const Timeout(Duration(minutes: 8)),
  );
}
