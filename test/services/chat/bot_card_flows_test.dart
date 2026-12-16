// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/fpchat_format.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/services/web/facade/character/character_card_edits.dart';
import 'package:front_porch_ai/services/storage/settings/generation_settings.dart';
import 'package:front_porch_ai/services/web/facade/group_member_edit.dart';
import 'package:front_porch_ai/ui/pages/edit_character_page/edit_character_page.dart';
import 'package:front_porch_ai/utils/utils.dart' show PngMetadataUtils;

import '../../../integration_test/support/e2e_sandbox.dart';
import '../../helpers/chat_db_teardown.dart';
import '../../helpers/chat_service_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'legacy card conversions keep shared text and isolate saved rules',
    () async {
      final (chat, storage, library, _) = await openIsolatedChat();
      final card = CharacterCard(
        name: 'Last Train',
        description: 'Station guide',
        personality: 'Quiet',
        scenario: 'At dusk',
        firstMessage: 'Which way?',
        mesExample: 'Track two.',
        rawExtensions: {'foreign': 42},
      );
      expect(await persistCharacterCard(library, storage, card), isNotNull);
      await chat.setActiveCharacter(card);
      final original = chat.currentSessionId!;

      Future<void> convert(CardMode mode) async {
        final draft = EditCharacterDraft(
          card,
          porchLifeNeedsDefault: () => false,
        );
        draft.cardMode = mode;
        EditCharacterCardWriter(character: card, draft: draft).writeFields();
        draft.dispose();
        await library.updateCharacter(card);
      }

      const behavior = 'Offer one hint.';
      final rules = '🧭' * 2010;
      applyCharacterFields(card, {
        'cardType': 'bot',
        'behaviorInstructions': behavior,
        'keepInactiveRules': true,
      }, needsSimDefault: false);
      await library.updateCharacter(card);
      await chat.startNewChat();
      final botSession = chat.currentSessionId!;
      expect(chat.sessionGenSettings.soloBot?.instructions, behavior);
      applyCharacterFields(card, {
        'cardType': 'scenario',
        'facilitationRules': rules,
        'keepInactiveRules': true,
      }, needsSimDefault: false);
      expect(card.behaviorInstructions, isEmpty);
      expect(BotCardSnapshot.fromCard(card), isNull);
      expect(ScenarioCardSnapshot.fromCard(card)!.rules, '🧭' * 2000);

      await convert(CardMode.character);
      await chat.startNewChat();
      expect(chat.sessionGenSettings.soloBot, isNull);
      expect(chat.sessionGenSettings.soloScenario, isNull);
      final copy = (await V2CardService().readCard(card.imagePath!))!;
      expect(copy.cardMode, CardMode.character);
      expect(copy.rawExtensions, isNot(contains(cardModeExtension)));
      expect(copy.rawExtensions?['foreign'], 42);
      expect(copy.behaviorInstructions, isEmpty);
      expect(copy.facilitationRules, isEmpty);
      final draft = EditCharacterDraft(
        copy,
        porchLifeNeedsDefault: () => false,
      );
      addTearDown(draft.dispose);
      expect(draft.behaviorController.text, behavior);
      expect(draft.facilitationController.text, rules);
      expect(copy.description, 'Station guide');
      expect(copy.personality, 'Quiet');
      expect(copy.scenario, 'At dusk');
      expect(copy.firstMessage, 'Which way?');
      expect(copy.mesExample, 'Track two.');

      await convert(CardMode.scenario);
      expect(card.facilitationRules, rules);
      await chat.startNewChat();
      expect(chat.sessionGenSettings.soloScenario?.rules, '🧭' * 2000);
      await chat.loadSession(botSession);
      expect(chat.sessionGenSettings.soloBot?.instructions, behavior);
      await chat.loadSession(original);
      expect(chat.sessionGenSettings.soloScenario, isNull);
      expect(chat.sessionGenSettings.soloBot, isNull);

      draft.cardMode = CardMode.bot;
      draft.keepScenario = false;
      EditCharacterCardWriter(character: copy, draft: draft).writeFields();
      expect(copy.behaviorInstructions, behavior);
      expect(jsonEncode(copy.toJson()), isNot(contains('🧭')));
    },
  );

  test(
    'a rejected group portrait write leaves the open member unchanged',
    () async {
      final root = await Directory.systemTemp.createTemp('card_group_');
      final paths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = SandboxPathProvider(root.path);
      SharedPreferences.setMockInitialValues({'update_auto_check': false});
      final db = AppDatabase.forTesting(sameIsolate: true);
      addTearDown(() async {
        await db.close();
        PathProviderPlatform.instance = paths;
        await root.delete(recursive: true);
      });
      final storage = StorageService();
      await storage.initialized;
      final library = CharacterRepository(db, storage);
      final groups = GroupChatRepository(storage, db);
      final group = GroupChat(id: 'station', name: 'Station');
      await groups.save(group);
      final original = CharacterCard(name: 'Guide')
        ..setBotCard(true, 'Library only.');
      await persistCharacterCard(library, storage, original);
      final roster = GroupRosterEditor(db: db, groupsDir: storage.groupsDir);
      final id = await roster.add(
        characters: library,
        groupId: group.id,
        character: original,
      );
      final chat = buildTestChatService(db, storage, repository: library);
      addTearDown(chat.dispose);
      await chat.setActiveGroup(group, groupRepo: groups);
      final editor = GroupMemberEdit(db, storage, chat, null, groups);
      final stored = GroupMemberEdit(db, storage, null, null, groups);
      final avatar = File(
        p.join(storage.groupsDir.path, group.id, 'avatars', '$id.png'),
      );
      final bytes = await avatar.readAsBytes();
      final live = chat.groupCharacters.single;
      final before = jsonEncode(live.toJson());
      final persisted = await stored.detail(group.id, id);
      final changes = {
        'name': 'Updated guide',
        'cardType': 'scenario',
        'facilitationRules': 'Introduce the station.',
        'keepInactiveRules': false,
      };

      await avatar.writeAsBytes([1, 2, 3]);
      await expectLater(
        editor.update(group.id, id, changes),
        throwsFormatException,
      );
      expect(await stored.detail(group.id, id), persisted);
      expect(jsonEncode(chat.groupCharacters.single.toJson()), before);
      expect((await editor.detail(group.id, id))!['cardType'], 'bot');
      expect(await avatar.readAsBytes(), [1, 2, 3]);

      await chat.startNewChat();
      expect(
        chat.sessionGenSettings.groupBots[id]?.instructions,
        'Library only.',
      );
      expect(chat.sessionGenSettings.groupScenarios, isEmpty);

      await avatar.writeAsBytes(bytes);
      expect(await editor.update(group.id, id, changes), isTrue);
      final updated = chat.groupCharacters.single;
      expect(updated.name, 'Updated guide');
      expect(updated.facilitationRules, 'Introduce the station.');
      expect(updated.imagePath, live.imagePath);
      expect(updated.originLibraryDbId, live.originLibraryDbId);
      expect((await stored.detail(group.id, id))!['cardType'], 'scenario');
      expect(
        (await editor.detail(group.id, id))!['behaviorInstructions'],
        isEmpty,
      );
      expect(
        (await V2CardService().readCard(avatar.path))!.cardMode,
        CardMode.scenario,
      );
      expect(original.behaviorInstructions, 'Library only.');
      expect(
        chat.sessionGenSettings.groupBots[id]?.instructions,
        'Library only.',
      );
      await chat.startNewChat();
      expect(chat.sessionGenSettings.groupBots, isEmpty);
      expect(
        chat.sessionGenSettings.groupScenarios[id]?.rules,
        'Introduce the station.',
      );
    },
  );

  test('a rejected desktop conversion leaves shared fields unchanged', () {
    final card = CharacterCard(
      name: 'Guide',
      rawExtensions: {'front_porch_inactive_card_rules': 'opaque'},
    )..setBotCard(true, 'Library only.');
    final draft = EditCharacterDraft(card, porchLifeNeedsDefault: () => false);
    addTearDown(draft.dispose);
    draft.nameController.text = 'Changed';
    draft.cardMode = CardMode.character;
    final before = jsonEncode(card.toJson());
    expect(
      EditCharacterCardWriter(character: card, draft: draft).writeFields,
      throwsFormatException,
    );
    expect(jsonEncode(card.toJson()), before);
  });

  test('a rejected web conversion leaves shared fields unchanged', () {
    final card = CharacterCard(
      name: 'Guide',
      rawExtensions: {'front_porch_inactive_card_rules': 'opaque'},
    )..setBotCard(true, 'Library only.');
    final before = jsonEncode(card.toJson());
    expect(
      () => applyCharacterFields(card, {
        'cardType': 'character',
        'name': 'Changed',
        'keepInactiveRules': true,
        'zonosAccent': null,
      }, needsSimDefault: false),
      throwsFormatException,
    );
    expect(jsonEncode(card.toJson()), before);
  });

  test(
    'a group export uses current rules in both JSON and the embedded portrait',
    () async {
      final root = await Directory.systemTemp.createTemp('card_group_');
      final paths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = SandboxPathProvider(root.path);
      SharedPreferences.setMockInitialValues({'update_auto_check': false});
      final db = AppDatabase.forTesting(sameIsolate: true);
      addTearDown(() async {
        await db.close();
        PathProviderPlatform.instance = paths;
        await root.delete(recursive: true);
      });
      final storage = StorageService();
      await storage.initialized;
      final library = CharacterRepository(db, storage);
      final groups = GroupChatRepository(storage, db);
      final group = GroupChat(id: 'station', name: 'Station');
      await groups.save(group);
      final original = CharacterCard(name: 'Guide')
        ..setBotCard(true, 'Library only.');
      await persistCharacterCard(library, storage, original);
      final roster = GroupRosterEditor(db: db, groupsDir: storage.groupsDir);
      final id = await roster.add(
        characters: library,
        groupId: group.id,
        character: original,
      );
      final editor = GroupMemberEdit(db, storage, null, null, groups);
      final exporter = GroupCardExporter(groups, storage, db);
      final output = p.join(root.path, 'group.png');

      final avatar = File(
        p.join(storage.groupsDir.path, group.id, 'avatars', '$id.png'),
      );
      final stale = await avatar.readAsBytes();
      Future<void> checkExport({required bool keep}) async {
        expect(
          await editor.update(group.id, id, {
            'cardType': 'character',
            'keepInactiveRules': keep,
            'behaviorInstructions': 'Group only.',
          }),
          isTrue,
        );
        final current = (await V2CardService().readCard(avatar.path))!;
        expect(current.cardMode, CardMode.character);
        expect(current.editorRulesFor(CardMode.bot), keep ? 'Group only.' : '');
        // Previously saved groups can still carry the original library PNG.
        await avatar.writeAsBytes(stale);
        expect(await exporter.exportToFile(group, output), isTrue);
        final data = PngMetadataUtils.extractTextChunk(
          await File(output).readAsBytes(),
          GroupCardService.groupChunkKeyword,
        )!;
        final groupJson = jsonDecode(utf8.decode(base64Decode(data)));
        final raw = groupJson['raw_member_data'].single;
        final image = base64Decode(raw['avatar_base64']);
        final payload = PngMetadataUtils.extractTextChunk(image, 'chara')!;
        final portrait = jsonDecode(utf8.decode(base64Decode(payload)))['data'];
        for (final member in [groupJson['members'].single, raw, portrait]) {
          final text = jsonEncode(member);
          expect(text, isNot(contains('Library only.')));
          expect(text.contains('Group only.'), keep);
          expect(text, isNot(contains(cardModeExtension)));
        }
        final libraryCopy = await V2CardService().readCard(original.imagePath!);
        expect(libraryCopy!.behaviorInstructions, 'Library only.');
      }

      await checkExport(keep: true);
      await checkExport(keep: false);
    },
  );

  test(
    'legacy promotion retires stale rules and preserves unknown extension data',
    () {
      const key = 'front_porch_inactive_card_rules';
      final card = CharacterCard(
        name: 'Station',
        rawExtensions: {
          key: {
            'behavior_instructions': 'Previous instructions',
            'facilitation_rules': 'Scene rules',
            'future': [42],
          },
        },
      );
      applyCharacterFields(card, {
        'cardType': 'bot',
        'behaviorInstructions': 'Replacement',
      }, needsSimDefault: false);
      expect(card.behaviorInstructions, 'Replacement');
      expect(
        jsonEncode(card.toJson()),
        isNot(contains('Previous instructions')),
      );
      expect(card.editorRulesFor(CardMode.scenario), 'Scene rules');
      applyCharacterFields(card, {
        'cardType': 'scenario',
        'facilitationRules': '',
      }, needsSimDefault: false);
      expect(card.facilitationRules, isEmpty);
      expect(jsonEncode(card.toJson()), isNot(contains('Scene rules')));
      applyCharacterFields(card, {
        'cardType': 'character',
        'keepInactiveRules': false,
      }, needsSimDefault: false);
      expect(card.rawExtensions?[key], {
        'future': [42],
      });
      card.rawExtensions = {key: 'opaque'};
      applyCharacterFields(card, {
        'cardType': 'character',
        'keepInactiveRules': true,
      }, needsSimDefault: false);
      expect(card.rawExtensions?[key], 'opaque');
    },
  );

  test(
    'Character to Scenario and back survives JSON with both rule sets',
    () async {
      final dir = await Directory.systemTemp.createTemp('card_json_');
      addTearDown(() => dir.delete(recursive: true));
      final file = p.join(dir.path, 'crossroads.json');
      final card = CharacterCard(
        name: 'Crossroads',
        alternateGreetings: ['Hello', 'Welcome'],
      );
      applyCharacterFields(card, {
        'cardType': 'scenario',
        'keepInactiveRules': true,
        'facilitationRules': 'Wait for a choice.',
        'behaviorInstructions': 'Give directions.',
      }, needsSimDefault: false);
      expect(card.isScenarioCard, isTrue);
      expect(card.behaviorInstructions, isEmpty);
      applyCharacterFields(card, {
        'cardType': 'character',
        'keepInactiveRules': true,
      }, needsSimDefault: false);

      final service = V2CardService();
      await service.saveCardAsJson(card, file);
      final copy = (await service.readCardFromJsonFile(file))!;
      expect(copy.cardMode, CardMode.character);
      expect(copy.alternateGreetings, ['Hello', 'Welcome']);
      expect(copy.editorRulesFor(CardMode.bot), 'Give directions.');
      expect(copy.editorRulesFor(CardMode.scenario), 'Wait for a choice.');
      const unknown = {'version': 2, 'kind': 'bot'};
      copy.rawExtensions![cardModeExtension] = unknown;
      final before = jsonEncode(copy.rawExtensions);
      applyCharacterFields(copy, {
        'cardType': 'bot',
        'keepInactiveRules': false,
      }, needsSimDefault: false);
      expect(copy.hasUnsupportedCardMode, isTrue);
      expect(jsonEncode(copy.rawExtensions), before);
    },
  );

  test('a transcript-only import captures the destination Bot mode', () async {
    final (chat, _, library, _) = await openIsolatedChat();
    const guidance = 'Ask about the next step.';
    final card = CharacterCard(name: 'Juniper', firstMessage: 'Welcome.')
      ..setBotCard(true, guidance);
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
    expect(chat.sessionGenSettings.soloBot?.instructions, guidance);

    final imported = chat.currentSessionId!;
    await chat.startNewChat();
    await chat.loadSession(imported);
    expect(chat.sessionGenSettings.soloBot?.instructions, guidance);
    expect(chat.messages.last.displayText, 'Please come in.');
    expect(chat.messages.last.isBotProse, isTrue);
    expect(chat.messages.first.isBotProse, isFalse);
  });

  test('mixed transcript fallback keeps the source presentation', () async {
    final (chat, _, library, _) = await openIsolatedChat();
    final card = CharacterCard(name: 'Juniper')..setBotCard(true, 'Coach.');
    await library.addCharacter(card);
    await chat.setActiveCharacter(card);

    final source = [
      ChatMessage(
        text: 'Start here.',
        sender: 'Juniper',
        isUser: false,
        metadata: {'presentation': botPresentation},
      ),
      ChatMessage(text: '*nods* "Welcome."', sender: 'Lookout', isUser: false),
      ChatMessage(text: '*walks away*', sender: 'Juniper', isUser: false),
    ];
    final transcript = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'fpai': {
            'version': 1,
            'stamp_version': kFpchatStampVersion,
            'character': {'group_id': 'synthetic-group'},
          },
          'messages': source.map(laneAMessage).toList(),
        }),
      ),
    );

    final result = await chat.importChatPackage(transcript);
    expect(result.fullRestore, isFalse);
    expect(chat.sessionGenSettings.soloBot?.instructions, 'Coach.');
    expect(chat.messages.map((message) => message.isBotProse), [
      true,
      false,
      false,
    ]);
    expect(
      chat.messages.map((message) => message.text),
      source.map((message) => message.text),
    );
  });

  test('JSONL keeps Bot prose when imported into a Character chat', () async {
    final (chat, _, library, _) = await openIsolatedChat();
    final card = CharacterCard(name: 'Lookout');
    await library.addCharacter(card);
    await chat.setActiveCharacter(card);
    final transcript = encodeSillyTavernJsonl([
      ChatMessage(
        text: 'Let us practice.',
        sender: 'Juniper',
        isUser: false,
        metadata: {'presentation': botPresentation},
      ),
      ChatMessage(text: '*opens a notebook*', sender: 'Lookout', isUser: false),
    ]);
    await chat.importChatPackage(Uint8List.fromList(utf8.encode(transcript)));
    expect(chat.sessionGenSettings.soloBot, isNull);
    expect(chat.messages.map((message) => message.isBotProse), [true, false]);
  });

  test(
    'Bot replaces the stock role and retains explicit prompt sources',
    () async {
      final (chat, storage, _, _) = await openIsolatedChat();
      final card = CharacterCard(name: 'Track Coach');
      final source = chat.promptAssembler.source;
      expect(
        storage.generationSettings.systemPrompt,
        GenerationSettings.defaultSystemPrompt,
      );
      expect(
        source.resolveOneToOneBase(card),
        GenerationSettings.defaultSystemPrompt,
      );
      expect(source.resolveOneToOneBase(card, bot: true), isEmpty);

      await storage.generationSettings.setSystemPrompt('User voice.');
      expect(source.resolveOneToOneBase(card, bot: true), 'User voice.');
      card.systemPrompt = 'Card voice.';
      expect(source.resolveOneToOneBase(card, bot: true), 'Card voice.');
      chat.sessionGenSettings.systemPromptSource = 'user';
      expect(source.resolveOneToOneBase(card, bot: true), 'User voice.');
    },
  );

  test(
    'Selecting a Bot opening preserves prose through session reload',
    () async {
      final (chat, _, library, _) = await openIsolatedChat();
      final card = CharacterCard(
        name: 'Track Coach',
        firstMessage: 'What shall we practice?',
        alternateGreetings: ['Keeper: “Last train.” *The bell rings.*'],
        frontPorchExtensions: FrontPorchExtensions(
          characterEmotion: 'warm',
          greetingSeeds: const [
            GreetingRealismSeed(characterEmotion: 'furious'),
          ],
        ),
      )..setBotCard(true, 'Ask which topic needs practice.');
      await library.addCharacter(card);
      await chat.setActiveCharacter(card);
      final original = chat.currentSessionId!;
      expect(chat.messages.first.isBotProse, isTrue);

      await chat.selectGreeting(1);
      expect(chat.messages.first.isBotProse, isTrue);

      await chat.startNewChat();
      await chat.loadSession(original);
      final opening = chat.messages.first;
      expect(opening.isBotProse, isTrue);

      expect(opening.displayText, card.alternateGreetings.single);
      expect(opening.toPromptHistoryLine(), startsWith('Track Coach: Keeper:'));
    },
  );

  test('Card keeps full rules while the session keeps a bounded snapshot', () {
    final rule = '🧭' * 2000 + 'Ask one question.';
    final card = CharacterCard(name: 'Track Coach')..setBotCard(true, rule);
    expect(card.behaviorInstructions, rule);
    expect(BotCardSnapshot.fromCard(card)!.instructions, '🧭' * 2000);
  });

  test(
    'Bot and opaque future modes survive a persisted PNG round trip',
    () async {
      final (_, storage, library, _) = await openIsolatedChat();
      final service = V2CardService();
      final bot = CharacterCard(name: 'Juniper', scenario: 'Interview coaching')
        ..setBotCard(true, 'Offer one question.');
      expect(await persistCharacterCard(library, storage, bot), isNotNull);
      final reopenedBot = (await service.readCard(bot.imagePath!))!;
      expect(reopenedBot.isBotCard, isTrue);
      expect(reopenedBot.behaviorInstructions, 'Offer one question.');
      expect(reopenedBot.scenario, 'Interview coaching');

      const foreign = {
        'version': 2,
        'kind': 'scenario',
        'facilitation_rules': 'Leave the next move open.',
      };
      final card = CharacterCard(name: 'Quiet Station')
        ..rawExtensions = {botCardExtension: foreign};
      expect(await persistCharacterCard(library, storage, card), isNotNull);
      final read = (await service.readCard(card.imagePath!))!;
      expect(read.cardTypeLabel, 'unsupported');
      applyCharacterFields(read, {
        'name': 'New Station',
        'cardType': 'character',
      }, needsSimDefault: false);
      await service.saveCardAsPng(read, card.imagePath!, null);
      final roundTrip = (await service.readCard(card.imagePath!))!;
      expect(roundTrip.rawExtensions?[botCardExtension], foreign);
      expect(roundTrip.name, 'New Station');
    },
  );

  test('Scenario and Bot share one card type without sharing guidance', () {
    final card = CharacterCard(name: 'Juniper')
      ..rawExtensions = {'foreign_tool': true}
      ..setScenarioCard(true, 'Leave the next choice open.');
    expect(card.cardMode, CardMode.scenario);
    expect(card.facilitationRules, 'Leave the next choice open.');

    applyCharacterFields(card, {
      'cardType': 'bot',
      'behaviorInstructions': 'Offer one exercise.',
    }, needsSimDefault: false);
    expect(card.cardMode, CardMode.bot);
    expect(card.behaviorInstructions, 'Offer one exercise.');
    expect(card.facilitationRules, isEmpty);

    applyCharacterFields(card, {
      'cardType': 'scenario',
      'facilitationRules': 'Leave the next choice open.',
    }, needsSimDefault: false);
    expect(card.cardMode, CardMode.scenario);
    expect(card.behaviorInstructions, isEmpty);

    applyCharacterFields(card, {
      'cardType': 'character',
    }, needsSimDefault: false);
    expect(card.cardMode, CardMode.character);
    expect(card.rawExtensions, {'foreign_tool': true});
  });

  test(
    'a Bot and a Scenario keep separate snapshots in one saved group',
    () async {
      final (chat, storage, library, groups) = await openIsolatedChat();
      final bot = CharacterCard(
        name: 'Juniper',
        firstMessage: 'Let us practice.',
      )..setBotCard(true, 'Start with one step.');
      final scene = CharacterCard(
        name: 'Station',
        scenario: 'A quiet reading room.',
      )..setScenarioCard(true, 'Wait for the player’s choice.');
      await persistCharacterCard(library, storage, bot);
      await persistCharacterCard(library, storage, scene);
      await chat.setActiveCharacter(bot);
      await chat.forkToGroupChat([scene], groups, groupName: 'Mixed formats');
      final sessionId = chat.currentSessionId!;
      await chat.startNewChat();
      await chat.loadSession(sessionId);

      expect(
        chat.sessionGenSettings.groupBots.values.single.instructions,
        'Start with one step.',
      );
      expect(
        chat.sessionGenSettings.groupScenarios.values.single.rules,
        'Wait for the player’s choice.',
      );
      expect(chat.messages.first.isBotProse, isTrue);
      expect(chat.messages.first.isScenarioProse, isFalse);
    },
  );

  test('Old Bot rules survive a saved card edit and a new chat', () async {
    final (chat, _, library, _) = await openIsolatedChat();
    const firstRules = 'Use written feedback.';
    const nextRules = 'Use silent practice.';
    final card = CharacterCard(
      name: 'Track Coach',
      firstMessage: 'What shall we practice?',
    )..setBotCard(true, firstRules);
    await library.addCharacter(card);
    await chat.setActiveCharacter(card);
    final original = chat.currentSessionId!;
    expect(chat.sessionGenSettings.soloBot?.instructions, firstRules);

    card.setBotCard(true, nextRules);
    await library.updateCharacter(card);
    await chat.startNewChat();
    expect(chat.currentSessionId, isNot(original));
    expect(chat.sessionGenSettings.soloBot?.instructions, nextRules);
    await chat.loadSession(original);
    expect(chat.sessionGenSettings.soloBot?.instructions, firstRules);
    expect(chat.messages.first.isBotProse, isTrue);
  });

  test(
    'web create, portable JSON and opaque-mode edits preserve card data',
    () {
      final card = newCharacterFromFields({
        'name': 'Track Coach',
        'cardType': 'bot',
        'description': 'Interview coach',
        'scenario': 'Practice introductions',
        'behaviorInstructions': 'Offer one prompt.',
      })!;
      expect(card.cardTypeLabel, 'bot');
      expect(card.behaviorInstructions, 'Offer one prompt.');
      final data = card.toJson();
      expect(data['scenario'], 'Practice introductions');
      expect(data['extensions'][botCardExtension]['kind'], 'bot');

      const opaque = {
        'version': 2,
        'kind': 'bot',
        'example': ['keep'],
      };
      card.rawExtensions = {botCardExtension: opaque, 'unrelated': true};
      applyCharacterFields(card, {
        'cardType': 'character',
        'name': 'New name',
      }, needsSimDefault: false);
      expect(card.name, 'New name');
      expect(card.cardTypeLabel, 'unsupported');
      expect(card.rawExtensions, {botCardExtension: opaque, 'unrelated': true});
    },
  );

  test('a full chat package retains its captured Bot and opening', () async {
    final (chat, _, library, _) = await openIsolatedChat();
    final card = CharacterCard(
      name: 'Track Coach',
      scenario: 'Practice silently.',
      firstMessage: 'Write your opening sentence.',
    )..setBotCard(true, 'Offer one prompt.');
    await library.addCharacter(card);
    await chat.setActiveCharacter(card);
    final package = (await chat.chatPackager.exportToFpchat())!;

    card.scenario = 'Practice out loud.';
    await library.updateCharacter(card);
    await chat.startNewChat();
    expect(chat.sessionGenSettings.soloBot?.scope, 'Practice out loud.');
    expect(
      (await chat.chatImporter.importChatPackage(package)).fullRestore,
      isTrue,
    );
    expect(chat.sessionGenSettings.soloBot?.scope, 'Practice silently.');
    expect(chat.messages.first.isBotProse, isTrue);
    await chat.estimateContextBudgetNow();
    final estimate = chat.lastPromptSections.values.join('\n');
    expect('Practice silently.'.allMatches(estimate), hasLength(1));
    expect(estimate, isNot(contains('Practice out loud.')));
  });

  test('Bot preview uses frozen macros and isolates variable writes', () async {
    final (chat, storage, library, _) = await openIsolatedChat();
    final card = CharacterCard(
      name: 'Track Coach',
      scenario: 'Quiet practice',
      description: 'Patient mentor',
      personality: 'Methodical',
      mesExample:
          'My role is {{description}}, my style {{personality}}, '
          'and our scope {{scenario}}.{{incvar::preview}}',
    )..setBotCard(true, '{{incglobalvar::preview}}');
    await library.addCharacter(card);
    await chat.setActiveCharacter(card);
    card.description = 'New mentor';
    card.personality = 'New style';
    card.scenario = 'New scope';
    await chat.estimateContextBudgetNow();
    await chat.estimateContextBudgetNow();

    final prompt = chat.lastPromptSections.values.join('\n');
    expect(
      prompt,
      contains(
        'My role is Patient mentor, my style Methodical, '
        'and our scope Quiet practice.',
      ),
    );
    expect(storage.lorebookSettings.getGlobalMacroVar('preview'), isNull);
    expect(
      chat.promptAssembler.blocks.macroContext(card).getLocalVar!('preview'),
      isNull,
    );
  });

  test(
    'Bot macro context uses the shared setting or its captured scope',
    () async {
      final (chat, _, _, _) = await openIsolatedChat();
      final card = CharacterCard(name: 'Coach', scenario: 'Individual scope')
        ..setBotCard(true, 'Help plan the next step.');
      final context = chat.promptAssembler.blocks.macroContext(
        card,
        scenario: 'Shared setting',
        bot: BotCardSnapshot.fromCard(card),
      );
      expect(context.scenario, 'Shared setting');
      final emptySetting = chat.promptAssembler.blocks.macroContext(
        card,
        scenario: ' ',
        bot: BotCardSnapshot.fromCard(card),
        preview: true,
      );
      expect(emptySetting.scenario, 'Individual scope');
    },
  );

  test(
    'Bot private thought stays out of replies and streamed speech',
    () async {
      final (chat, storage, library, _) = await openIsolatedChat();
      final card = CharacterCard(name: 'Juniper', firstMessage: 'Welcome.')
        ..setBotCard(true, 'Offer one exercise.');
      await library.addCharacter(card);
      await chat.setActiveCharacter(card);
      final provider = _BotTurnLlm([
        '<th',
        'ink>Private planning. ',
        '</think>',
      ]);
      chat.testLlmServiceOverride = provider;
      final said = <String>[];
      final subscription = chat.sentenceStream.listen(said.add);
      addTearDown(subscription.cancel);
      await chat.sendMessage('What should I practice?');
      expect(chat.messages.last.displayText, isEmpty);
      expect(chat.messages.last.thinkingContent, contains('Private planning'));
      expect(said.join(), isNot(contains('Private')));

      chat.editMessage(chat.messages.length - 1, 'Start here. Keep it short.');
      await storage.generationSettings.setOutputSanitizerEnabled(true);
      await storage.generationSettings.setOutputSanitizerRules(const [
        OutputSanitizerRule(id: 1, find: 'an unclear', replace: 'a clear'),
      ]);
      provider.chunks = [
        '<think>Hidden again.</think>',
        ' Make an unclear outline.',
      ];
      await chat.continueGeneration();
      expect(
        chat.messages.last.displayText,
        'Start here. Keep it short. Make a clear outline.',
      );
      expect(said.join(), isNot(contains('Hidden again')));
    },
  );

  test(
    'Director and away turns use Bot instructions for their audience',
    () async {
      final (chat, storage, library, groups) = await openIsolatedChat();
      final coach = CharacterCard(
        name: 'Juniper',
        firstMessage: 'Welcome.',
        scenario: 'Quiet interview practice',
        systemPrompt: 'CARD_PROMPT for {{char}}. Room: {{getvar::bot_room}}.',
        postHistoryInstructions:
            'CARD_POST for {{char}}. Tone: {{getvar::bot_tone}}.',
        mesExample: '{{setvar::bot_tone::warm}}A sample reply.',
      )..setBotCard(true, 'Use this scope: {{scenario}}.');
      final companion = CharacterCard(name: 'Mara', firstMessage: 'Hello.');
      await persistCharacterCard(library, storage, coach);
      await persistCharacterCard(library, storage, companion);
      final provider = _BotTurnLlm(['Consider an outline.']);
      chat.testLlmServiceOverride = provider;
      await chat.setActiveCharacter(coach);
      await chat.forkToGroupChat([companion], groups, groupName: 'Practice');
      final bot = chat.groupCharacters.firstWhere(
        (member) => member.name == coach.name,
      );

      chat.activeGroup!
        ..personality = 'GROUP_PERSONALITY'
        ..postHistoryInstructions = 'GROUP_POST for {{char}}.';
      await chat.estimateContextBudgetNow();
      final preview = chat.lastPromptSections.values.join('\n');
      expect(preview, contains('CARD_PROMPT for Juniper.'));
      expect(preview, contains('CARD_POST for Juniper. Tone: warm.'));
      expect(
        chat.promptAssembler.blocks.macroContext(bot).getLocalVar!('bot_tone'),
        isNull,
      );
      expect(preview, contains('GROUP_POST for Juniper.'));
      expect(preview, contains('GROUP_PERSONALITY'));

      const sharedSetting = 'Shared workshop. {{setvar::bot_room::quiet}}';
      chat.activeGroup!.scenario = sharedSetting;
      await chat.estimateContextBudgetNow();
      final updatedPreview = chat.lastPromptSections.values.join('\n');
      expect(
        chat.lastPromptSections.values.map((section) => section.trim()),
        contains('Shared workshop.'),
      );
      expect(updatedPreview, contains('Room: quiet.'));
      expect(updatedPreview, isNot(contains('{{setvar::bot_room')));
      expect(
        chat.promptAssembler.blocks.macroContext(bot).getLocalVar!('bot_room'),
        isNull,
      );
      chat.activeGroup!.scenario = '';
      chat.setObserverMode(true);
      await chat.turnEngine.generate(GenerationMode.normal, forceSpeaker: bot);
      final directed = chat.lastPromptSections.values.join('\n');
      expect(directed, contains('Address the other participants directly.'));
      expect(
        provider.mouthPrompt,
        contains('Use this scope: Quiet interview practice.'),
      );
      expect(directed, isNot(contains('Speak directly to User')));
      expect(directed, isNot(contains('collaborative roleplay style')));
      expect(provider.mouthPrompt, contains('CARD_PROMPT for Juniper.'));
      expect(
        provider.mouthPrompt,
        contains('CARD_POST for Juniper. Tone: warm.'),
      );
      expect(provider.mouthPrompt, contains('GROUP_POST for Juniper.'));
      expect(provider.mouthPrompt, contains('GROUP_PERSONALITY'));

      chat.activeGroup!.scenario = sharedSetting;
      chat.setSystemPromptForGroupCharacter(
        bot,
        'OVERRIDE for {{char}}. Room: {{getvar::bot_room}}.',
      );
      chat.setObserverMode(false);
      chat.turnEngine.deps.doors.cast().idle.pendingIdleCue =
          'Only narrate your actions.';
      await chat.turnEngine.generate(
        GenerationMode.normal,
        forceSpeaker: bot,
        autonomous: true,
      );
      final away = provider.mouthPrompt;
      expect(away, contains('The conversation has gone quiet.'));
      expect(away, isNot(contains('Only narrate your actions')));
      expect(away, contains('OVERRIDE for Juniper. Room: quiet.'));
      expect(away, isNot(contains('{{setvar::bot_room')));
      expect(away, isNot(contains('CARD_PROMPT')));
      expect(away, contains('CARD_POST for Juniper.'));
      expect(away, contains('GROUP_POST for Juniper.'));
      expect(chat.messages.last.isBotProse, isTrue);
    },
  );

  test(
    'old Character session stays Character after the library is converted',
    () async {
      final (chat, _, library, _) = await openIsolatedChat();
      final card = CharacterCard(name: 'Coach', firstMessage: 'Hello.');
      await library.addCharacter(card);
      await chat.setActiveCharacter(card);
      final original = chat.currentSessionId!;
      card.setBotCard(true, 'Give a short exercise.');
      await library.updateCharacter(card);
      await chat.startNewChat();
      expect(chat.messages.first.isBotProse, isTrue);
      await chat.loadSession(original);
      expect(chat.sessionGenSettings.soloBot, isNull);
      expect(chat.messages.first.isBotProse, isFalse);
    },
  );

  test(
    'OpenCode snapshot and live adoption retain Bot guidance and project policy',
    () async {
      final root = await Directory.systemTemp.createTemp('bot_coworker_');
      addTearDown(() => root.delete(recursive: true));
      final store = WaifuStore('${root.path}/store');
      final card = CharacterCard(
        name: 'Track Coach',
        scenario: 'README feedback.',
      )..setBotCard(true, 'Offer one small change at a time.');
      final folder = '${root.path}/project';
      final session = WaifuSession(
        folderRoot: folder,
        coworker: card,
        mode: WaifuMode.plan,
      );
      await store.saveLast(session);
      final restored = (await store.loadSession(folder))!;
      expect(restored.folderRoot, folder);
      expect(restored.mode, WaifuMode.plan);
      expect(restored.pathMode, WaifuPathMode.folderJail);
      final sameDate = DateTime(2026, 11, 20);
      expect(
        buildWaifuCardPersona(restored.coworker, now: sameDate),
        buildWaifuCardPersona(card, now: sameDate),
      );
      expect(
        buildWaifuPlanAgentPrompt(restored.coworker),
        contains('Scope: README feedback.'),
      );
      card.scenario = 'Guide a project outline.';
      expect(waifuAdoptCoworker(restored, card), isTrue);
      expect(
        buildWaifuOpenCodeAgentPrompt(restored.coworker),
        contains('Guide a project outline.'),
      );
    },
  );
}

class _BotTurnLlm extends LLMService {
  _BotTurnLlm(this.chunks);

  List<String> chunks;
  String mouthPrompt = '';

  @override
  bool get isReady => true;

  @override
  String get backendName => 'Bot turn fixture';

  @override
  Stream<String> generateStream(GenerationParams params) async* {
    if (params.prompt.contains('Bot speaker:')) mouthPrompt = params.prompt;
    if (params.systemPrompt != null) yield* Stream.fromIterable(chunks);
  }
}

Future<(ChatService, StorageService, CharacterRepository, GroupChatRepository)>
openIsolatedChat() async {
  final root = Directory.systemTemp.createTempSync('bot_flows_');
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
  final groups = GroupChatRepository(storage, db);
  final chat =
      ChatService(
          KoboldService(storage),
          UserPersonaService(db),
          storage,
          WorldRepository(storage, db),
        )
        ..setDatabase(db)
        ..setCharacterRepository(library)
        ..setGroupChatRepository(groups);
  addTearDown(() async {
    await disposeChatThenCloseDb(chat, db);
    PathProviderPlatform.instance = originalPaths;
    await root.delete(recursive: true);
  });
  return (chat, storage, library, groups);
}
