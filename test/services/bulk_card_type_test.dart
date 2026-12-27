// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' show getCrc32;

import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_store/bulk_card_type.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/utils/png_metadata_utils.dart';
import 'package:front_porch_ai/services/web/facade/character/character_card_edits.dart';

import '../../integration_test/support/e2e_sandbox.dart';
import '../helpers/chat_db_teardown.dart';
import '../helpers/chat_service_harness.dart';

class _RosterReads extends QueryInterceptor {
  int rows = 0;

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    final result = await super.runSelect(executor, statement, args);
    if (statement.contains('group_members')) rows += result.length;
    return result;
  }
}

void main() {
  late _RosterReads rosterReads;
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late CharacterRepository repo;
  late StorageService storage;
  late ChatService chat;
  late BulkCardType convert;

  setUp(() async {
    final root = await Directory.systemTemp.createTemp('bulk_cards_');
    final paths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = SandboxPathProvider(root.path);
    SharedPreferences.setMockInitialValues({
      'update_auto_check': false,
      'realism_default': false,
      'journal_enabled': false,
    });
    rosterReads = _RosterReads();
    db = AppDatabase.forTesting(
      executor: NativeDatabase.memory().interceptWith(rosterReads),
    );
    storage = StorageService();
    await storage.initialized;
    repo = CharacterRepository(db, storage);
    chat = buildTestChatService(db, storage, repository: repo);
    convert = BulkCardType(db, storage, repo, chat);
    addTearDown(() async {
      await disposeChatThenCloseDb(chat, db);
      PathProviderPlatform.instance = paths;
      await root.delete(recursive: true);
    });
  });

  Future<CardTarget> save(CharacterCard card) async {
    await persistCharacterCard(repo, storage, card);
    return (id: card.dbId!, groupId: null);
  }

  test('mixed cards keep individual instructions, voices and chat snapshots through a round trip', () async {
    final original = CharacterCard(
      name: 'Station',
      firstMessage: 'Tickets, please.',
      scenario: 'Night market',
      alternateGreetings: ['Night train', 'Last stop'],
      ttsVoice: 'station-voice',
      rawExtensions: {
        'opaque': [1, 2],
      },
    );
    final first = await save(original);
    final guide = CharacterCard(name: 'Guide')
      ..saveCardType(
        CardMode.bot,
        behavior: 'Offer a map.',
        facilitation: '🧭' * 2100,
        keepInactiveRules: true,
      );
    final second = await save(guide);
    await chat.setActiveCharacter(original);
    final oldChat = chat.currentSessionId!;
    final updates = <int>[];
    final results = await convert.apply(
      [first, second, first],
      CardMode.scenario,
      onProgress: updates.add,
    );
    expect(results.map((r) => r.status), [
      TypeChange.changed,
      TypeChange.changed,
    ]);
    expect(updates, [1, 2]);
    expect(chat.sessionGenSettings.soloScenario, isNull);
    expect(original.cardMode, CardMode.character);
    await chat.startNewChat();
    expect(chat.sessionGenSettings.soloScenario, isNotNull);
    await chat.loadSession(oldChat);
    expect(chat.sessionGenSettings.soloScenario, isNull);

    final reader = V2CardService();
    final station = (await reader.readCard(original.imagePath!))!;
    expect(station.cardMode, CardMode.scenario);
    expect(station.scenario, 'Night market');
    expect(station.facilitationRules, isEmpty);
    expect(station.ttsVoice, 'station-voice');
    expect(station.alternateGreetings, ['Night train', 'Last stop']);
    expect(station.rawExtensions?['opaque'], [1, 2]);
    expect(
      (await reader.readCard(guide.imagePath!))!.facilitationRules,
      '🧭' * 2100,
    );
    await convert.apply([first, second], CardMode.character);
    await repo.loadCharacters();
    final neutral = repo.characters.singleWhere((c) => c.dbId == second.id);
    expect(neutral.cardMode, CardMode.character);
    expect(neutral.facilitationRules, isEmpty);
    expect(neutral.behaviorInstructions, isEmpty);
    expect(neutral.editorRulesFor(CardMode.bot), 'Offer a map.');
    await convert.apply([first, second], CardMode.bot);
    expect(
      (await reader.readCard(original.imagePath!))!.behaviorInstructions,
      isEmpty,
    );
    final restored = (await reader.readCard(guide.imagePath!))!;
    expect(restored.behaviorInstructions, 'Offer a map.');
    expect(restored.editorRulesFor(CardMode.scenario), '🧭' * 2100);
    expect(restored.facilitationRules, isEmpty);
  });

  test('type migration retains imported fields and every PNG byte outside the card chunk', () async {
    final card = CharacterCard(name: 'Crossing');
    final target = await save(card);
    final file = File(card.imagePath!);
    final png = await file.readAsBytes();
    final text = PngMetadataUtils.extractTextChunk(png, 'chara')!;
    final envelope = jsonDecode(utf8.decode(base64Decode(text)));
    envelope['data']['foreign_field'] = {'unknown': true};
    final importedText = base64Encode(utf8.encode(jsonEncode(envelope)));
    final imported = PngMetadataUtils.replaceTextChunk(
      png,
      'chara',
      importedText,
    )!;
    await file.writeAsBytes(imported);

    final result = await convert.apply([target], CardMode.bot);
    expect(result.single.status, TypeChange.changed);
    final bytes = await file.readAsBytes();
    final saved = jsonDecode(
      utf8.decode(
        base64Decode(PngMetadataUtils.extractTextChunk(bytes, 'chara')!),
      ),
    );
    expect(saved['data']['foreign_field'], {'unknown': true});
    expect(saved['data']['extensions'][cardModeExtension]['kind'], 'bot');
    expect(
      PngMetadataUtils.replaceTextChunk(bytes, 'chara', importedText),
      imported,
    );
  });

  test('unreadable, unknown and already matching cards stay byte-identical and do not stop a batch', () async {
    final cards = [
      CharacterCard(name: 'Damaged'),
      CharacterCard(
        name: 'Future',
        rawExtensions: {
          cardModeExtension: {'version': 99},
        },
      ),
      CharacterCard(
        name: 'Conflict',
        rawExtensions: {'front_porch_inactive_card_rules': 42},
      )..setBotCard(true, 'Keep this.'),
      CharacterCard(name: 'Already')..setScenarioCard(true, 'Keep playing.'),
      CharacterCard(name: 'Last'),
    ];
    final targets = [for (final card in cards) await save(card)];
    final files = [for (final card in cards) File(card.imagePath!)];
    await files.first.writeAsBytes([0, 1, 2]);
    final before = [for (final file in files.take(4)) await file.readAsBytes()];
    final results = await convert.apply(targets, CardMode.scenario);
    expect(results.map((r) => r.status), [
      TypeChange.failed,
      TypeChange.unsupported,
      TypeChange.unsupported,
      TypeChange.unchanged,
      TypeChange.changed,
    ]);
    expect(results.first.name, 'Damaged');
    expect([
      for (final file in files.take(4)) await file.readAsBytes(),
    ], before);
    expect(
      (await V2CardService().readCard(files.last.path))!.cardMode,
      CardMode.scenario,
    );
    expect(
      (await convert.apply(targets, CardMode.scenario)).last.status,
      TypeChange.unchanged,
    );
  });

  test('group members save privately, recover after a portrait failure and keep the current group chat', () async {
    final library = CharacterCard(
      name: 'Porter',
      title: 'First Officer',
      creator: 'Station',
      creatorNotes: 'Private metadata',
      characterVersion: 'v1',
    )..setBotCard(true, 'Check tickets.');
    await save(library);
    final group = GroupChat(
      id: 'group_platform',
      name: 'Platform',
      firstMessage: 'Ready to board?',
    );
    final groups = GroupChatRepository(storage, db);
    await groups.save(group);
    final roster = GroupRosterEditor(db: db, groupsDir: storage.groupsDir);
    final id = await roster.add(
      characters: repo,
      groupId: group.id,
      character: library,
    );
    final target = (id: id, groupId: group.id);
    await chat.setActiveGroup(group, groupRepo: groups);
    final oldChat = chat.currentSessionId!;
    final avatar = File(
      p.join(storage.groupsDir.path, group.id, 'avatars', '$id.png'),
    );
    final portrait = await avatar.readAsBytes();
    final original = (await V2CardService().readCard(avatar.path))!;
    expect(original.creatorNotes, 'Private metadata');
    final row = await roster.rowOf(group.id, id);
    await avatar.writeAsBytes([1, 2, 3]);
    expect(
      (await convert.apply([target], CardMode.scenario)).single.status,
      TypeChange.failed,
    );
    expect(await roster.rowOf(group.id, id), row);
    expect(chat.groupCharacters.single.cardMode, CardMode.bot);
    await avatar.writeAsBytes(portrait);
    final result = await convert.apply([
      (id: id, groupId: 'other'),
      target,
    ], CardMode.scenario);
    expect(result.map((r) => r.status), [
      TypeChange.failed,
      TypeChange.changed,
    ]);
    expect(chat.groupCharacters.single.cardMode, CardMode.scenario);
    expect(
      chat.sessionGenSettings.groupBots[id]?.instructions,
      'Check tickets.',
    );
    final migrated = (await V2CardService().readCard(avatar.path))!;
    expect(migrated.cardMode, CardMode.scenario);
    expect(migrated.creatorNotes, original.creatorNotes);
    expect(migrated.title, original.title);
    expect(migrated.creator, original.creator);
    expect(migrated.characterVersion, original.characterVersion);
    final originalText = PngMetadataUtils.extractTextChunk(portrait, 'chara')!;
    expect(
      PngMetadataUtils.replaceTextChunk(
        await avatar.readAsBytes(),
        'chara',
        originalText,
      ),
      portrait,
    );
    expect(
      (await V2CardService().readCard(library.imagePath!))!.cardMode,
      CardMode.bot,
    );
    await chat.startNewChat();
    expect(chat.sessionGenSettings.groupScenarios, contains(id));
    expect(chat.sessionGenSettings.groupBots, isEmpty);
    await chat.loadSession(oldChat);
    expect(chat.messages.first.text, 'Ready to board?');
    expect(
      chat.sessionGenSettings.groupBots[id]?.instructions,
      'Check tickets.',
    );
    expect(chat.sessionGenSettings.groupScenarios, isEmpty);
    await convert.apply([target], CardMode.character);
    final plain = (await V2CardService().readCard(avatar.path))!;
    expect(plain.cardMode, CardMode.character);
    expect(plain.behaviorInstructions, isEmpty);
    expect(plain.editorRulesFor(CardMode.bot), 'Check tickets.');
    await convert.apply([target], CardMode.bot);
    final saved = GroupMember.fromRow((await roster.rowOf(group.id, id))!)
        .toCharacterCard(resolvedImagePath: avatar.path);
    expect(saved.behaviorInstructions, 'Check tickets.');
    expect(saved.facilitationRules, isEmpty);
    expect(chat.groupCharacters.single.behaviorInstructions, 'Check tickets.');
  });

  test('migration preserves uncompressed iTXt labels, pixels and imported instructions', () async {
    final card = CharacterCard(name: 'Pier')
      ..setScenarioCard(true, 'Take turns.');
    final target = await save(card);
    final file = File(card.imagePath!);
    final data = PngMetadataUtils.extractTextChunk(
      await file.readAsBytes(),
      'chara',
    )!;
    final png = img.encodePng(img.Image(width: 6, height: 7));
    final end = png.length - 12;
    final typed = [
      ...ascii.encode('iTXtchara'),
      0,
      0,
      0,
      ...ascii.encode('en'),
      0,
      ...utf8.encode('Portrait'),
      0,
      ...ascii.encode(data),
    ];
    List<int> number(int value) =>
        (ByteData(4)..setUint32(0, value)).buffer.asUint8List();
    final before = Uint8List.fromList([
      ...png.take(end),
      ...number(typed.length - 4),
      ...typed,
      ...number(getCrc32(typed)),
      ...png.skip(end),
    ]);
    await file.writeAsBytes(before);
    final result = await convert.apply([target], CardMode.bot);
    expect(result.single.status, TypeChange.changed);
    final migrated = (await V2CardService().readCard(file.path))!;
    expect(migrated.cardMode, CardMode.bot);
    expect(migrated.editorRulesFor(CardMode.scenario), 'Take turns.');
    expect(
      PngMetadataUtils.replaceTextChunk(
        await file.readAsBytes(),
        'chara',
        data,
      ),
      before,
    );
  });

  test('converting a whole group reads only its confirmed members and leaves later additions alone', () async {
    final library = CharacterCard(name: 'Porter');
    final source = await save(library);
    final group = GroupChat(id: 'night_shift', name: 'Night Shift');
    await GroupChatRepository(storage, db).save(group);
    final roster = GroupRosterEditor(db: db, groupsDir: storage.groupsDir);
    Future<CardTarget> add() async {
      final id = await roster.add(
        characters: repo,
        groupId: group.id,
        character: library,
      );
      return (id: id, groupId: group.id);
    }

    final selected = [for (var i = 0; i < 12; i++) await add()];
    final lateMember = await add();
    final plainFile = File(
      p.join(
        storage.groupsDir.path,
        group.id,
        'avatars',
        '${selected.first.id}.png',
      ),
    );
    final photo = img.Image(width: 9, height: 16);
    photo.setPixelRgb(4, 7, 71, 25, 128);
    await plainFile.writeAsBytes(img.encodePng(photo));
    rosterReads.rows = 0;
    final result = await convert.apply(selected, CardMode.bot);
    expect(result, hasLength(selected.length));
    expect(result.map((r) => r.status), everyElement(TypeChange.changed));
    expect(
      rosterReads.rows,
      selected.length,
      reason: 'one member row per target, no full roster reads',
    );
    expect(
      (await V2CardService().readCard(plainFile.path))!.cardMode,
      CardMode.bot,
    );
    expect(
      img.decodePng(await plainFile.readAsBytes())!.getBytes(),
      photo.getBytes(),
    );
    final rows = await db.getGroupMembers(group.id);
    for (final row in rows) {
      final card = GroupMember.fromRow(row)
          .toCharacterCard(resolvedImagePath: '');
      expect(
        card.cardMode,
        row.id == lateMember.id ? CardMode.character : CardMode.bot,
      );
    }
    expect(
      (await V2CardService().readCard(library.imagePath!))!.cardMode,
      CardMode.character,
    );
    final before = await plainFile.readAsBytes();
    expect(
      (await convert.apply([source], CardMode.scenario)).single.status,
      TypeChange.changed,
    );
    expect(await db.getGroupMembers(group.id), rows);
    expect(await plainFile.readAsBytes(), before);
  });
}
