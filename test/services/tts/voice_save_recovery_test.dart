// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/database/character_voice_receipts.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/services/character_repository.dart';
import 'package:front_porch_ai/services/character_store/character_editor_write.dart';
import 'package:front_porch_ai/services/group_member_card_save.dart';
import 'package:front_porch_ai/services/folder_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/tts/zonos_voice_catalog.dart';
import 'package:front_porch_ai/services/v2_card_service.dart';
import 'package:front_porch_ai/services/web/facade/character_facade.dart';
import 'package:front_porch_ai/services/web/facade/character_library_facade.dart';
import 'package:front_porch_ai/utils/character_id.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

const _voice = 'zonos-ref-00000000-0000-0000-0000-000000000001';

ZonosReference _reference() {
  const rate = 24000;
  final wave = zonosWavHeader(rate * 2, rate, dataSize: rate * 2);
  for (var offset = 44; offset < wave.lengthInBytes; offset += 2) {
    wave.setInt16(offset, offset % 4 == 0 ? 500 : -500, Endian.little);
  }
  return readZonosReference(wave.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory work;
  late File databaseFile;
  late StorageService storage;
  late AppDatabase db;
  late CharacterRepository repo;

  Future<void> reopen() async {
    repo.dispose();
    await db.close();
    db = AppDatabase.forReunification(databaseFile);
    repo = CharacterRepository(db, storage);
    await repo.whenLoaded;
  }

  Future<CharacterCard> createCard(String filename, {String? voice}) async {
    final card = CharacterCard(name: 'Harbor Keeper', title: 'Original title', imagePath: p.join(storage.charactersDir.path, filename), ttsVoice: voice);
    await repo.saveNewCharacter(card, null);
    return card;
  }

  setUp(() async {
    work = await Directory.systemTemp.createTemp('fpai-voice-save-recovery-');
    databaseFile = File(p.join(work.path, 'library.sqlite'));
    SharedPreferences.setMockInitialValues({});
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) async => work.path);
    storage = StorageService();
    await storage.initialized;
    db = AppDatabase.forReunification(databaseFile);
    repo = CharacterRepository(db, storage);
    await repo.whenLoaded;
  });

  tearDown(() async {
    repo.dispose();
    await db.close();
    storage.dispose();
    await work.delete(recursive: true);
  });

  test('interruption after staging keeps the previous row and PNG, then retry publishes a complete revision', () async {
    final original = await createCard('keeper.png', voice: 'savannah');
    final id = original.dbId!;
    final oldPath = original.imagePath!;
    final previousBytes = await File(oldPath).readAsBytes();
    final edit = detachedCharacterForEditorSave(original)
      ..title = 'Revised title'
      ..ttsVoice = _voice;
    await db.customStatement('''
      CREATE TRIGGER interrupt_voice_receipt BEFORE INSERT ON character_voice_receipts
      BEGIN SELECT RAISE(ABORT, 'interrupted before commit'); END
    ''');
    final first = CharacterVoiceSave(db, 'edit-once', _voice, expectedVoice: 'savannah');
    await expectLater(first.run(() => repo.updateCharacter(edit)), throwsA(isA<Exception>()));
    expect(await db.characterVoiceReceipt('edit-once'), isNull);
    expect((await db.getCharacterById(id)).ttsVoice, 'savannah');
    expect(await File(oldPath).readAsBytes(), previousBytes);
    expect(edit.imagePath, oldPath);
    final revisions = Directory(p.join(storage.charactersDir.path, '.voice-cards'));
    expect(await revisions.list().isEmpty, isTrue);

    await reopen();
    expect((await repo.getActiveCharacterCardById(id))?.title, 'Original title');
    await db.customStatement('DROP TRIGGER interrupt_voice_receipt');
    await CharacterVoiceSave(db, 'edit-once', _voice, expectedVoice: 'savannah').run(() => repo.updateCharacter(edit));
    final receipt = await db.characterVoiceReceipt('edit-once');
    expect(receipt?.id, id);
    expect(receipt?.voice, _voice);
    await reopen();
    final stored = (await repo.getActiveCharacterCardById(id))!;
    expect(stored.title, 'Revised title');
    expect(stored.ttsVoice, _voice);
    expect(stableGroupIdFrom(stored.imagePath, stored.name), 'keeper');
    expect((await V2CardService().readCard(stored.imagePath!))?.ttsVoice, _voice);
    expect(await File(oldPath).readAsBytes(), previousBytes);
  });

  test('lost create acknowledgment and a repeated insert leave one card and one durable receipt', () async {
    final card = await CharacterVoiceSave(db, 'create-once', _voice).run(() => createCard('initial.png', voice: _voice));
    await reopen();
    final receipt = await db.characterVoiceReceipt('create-once');
    expect(receipt?.id, card.dbId);
    expect(receipt?.name, card.name);
    await expectLater(CharacterVoiceSave(db, 'create-once', _voice).run(() => createCard('repeated.png', voice: _voice)), throwsA(isA<Exception>()));
    expect((await db.getAllCharacters()).single.id, card.dbId);
    expect(await db.characterVoiceReceipt('create-once'), receipt);
  });

  test('a portrait operation that captured the old path retains the committed voice and card metadata', () async {
    final original = await createCard('portrait.png', voice: 'savannah');
    final updated = detachedCharacterForEditorSave(original)
      ..title = 'After voice Save'
      ..ttsVoice = _voice;
    await CharacterVoiceSave(db, 'portrait-race', _voice, expectedVoice: 'savannah').run(() => repo.updateCharacter(updated));
    final voicePath = updated.imagePath;
    await repo.updateCharacterImagePathOnly(original);
    final current = (await repo.getActiveCharacterCardById(original.dbId!))!;
    expect(current.imagePath, isNot(voicePath));
    expect(current.title, 'After voice Save');
    expect(current.ttsVoice, _voice);
    expect((await V2CardService().readCard(current.imagePath!))?.ttsVoice, _voice);
  });

  test('hosted readers and a partial edit follow the saved revision despite an older cache', () async {
    final original = await createCard('reader.png', voice: 'savannah');
    final otherReader = CharacterRepository(db, storage);
    addTearDown(otherReader.dispose);
    await otherReader.whenLoaded;

    final updated = detachedCharacterForEditorSave(original)
      ..title = 'New PNG title'
      ..ttsVoice = _voice;
    await CharacterVoiceSave(db, 'snapshot-once', _voice, expectedVoice: 'savannah').run(() => repo.updateCharacter(updated));
    expect(otherReader.characters.single.title, 'Original title');
    final facade = CharacterFacade(db, storage, null, null, otherReader);
    final detail = await facade.detail(original.dbId!);
    expect(detail?['title'], 'New PNG title');
    expect(detail?['ttsVoice'], _voice);
    expect((await facade.avatarFile(original.dbId!))?.path, updated.imagePath);
    final listed = (await facade.list(scope: 'allCharacters')).single;
    expect(listed['title'], 'New PNG title');
    expect(listed['ttsVoice'], _voice);
    final folders = FolderService(db);
    addTearDown(folders.dispose);
    final library = CharacterLibraryFacade(otherReader, folders, storage);
    final json = await library.exportJson(original.dbId!);
    expect(V2CardService().parseCardJson(json!.json)?.ttsVoice, _voice);
    final png = await library.exportPng(original.dbId!);
    final exported = await File(p.join(work.path, 'exported.png')).writeAsBytes(png!.bytes);
    expect((await V2CardService().readCard(exported.path))?.ttsVoice, _voice);
    expect(await facade.update(original.dbId!, {'description': 'An unrelated draft edit.'}), isTrue);
    final reopened = await facade.detail(original.dbId!);
    expect(reopened?['title'], 'New PNG title');
    expect(reopened?['ttsVoice'], _voice);
    expect(reopened?['description'], 'An unrelated draft edit.');
    expect(reopened?['imagePath'], isNot(detail?['imagePath']));
    final stale = detachedCharacterForEditorSave(updated)..description = 'A superseded description.';
    await expectLater(otherReader.updateCharacter(stale, expectedImagePath: updated.imagePath), throwsStateError);
    expect((await facade.detail(original.dbId!))?['description'], 'An unrelated draft edit.');
  });

  test('catalog activation can be repaired after the committed voice has been changed on the card', () async {
    final catalog = ZonosVoiceCatalog(storage.modelsDir, isReferenced: db.hasCommittedCharacterVoice);
    late Directory blocked;
    late String reserved;
    await expectLater(
      catalog.publishPrepared(
        name: 'Lantern Voice',
        reference: _reference(),
        embedding: Uint8List(192 * 4),
        owned: () => true,
        save: (voice) async {
          reserved = voice.id;
          await CharacterVoiceSave(db, 'catalog-once', voice.id).run(() => createCard('catalog.png', voice: voice.id));
          blocked = await Directory(p.join(catalog.directory.path, voice.id, 'metadata.json')).create();
          return true;
        },
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(await catalog.list(), isEmpty);
    await reopen();
    final current = repo.characters.single;
    await repo.updateCharacter(current..ttsVoice = 'savannah');
    expect((await db.characterVoiceReceipt('catalog-once'))?.voice, reserved);
    await blocked.delete();
    final restarted = ZonosVoiceCatalog(storage.modelsDir, isReferenced: db.hasCommittedCharacterVoice);
    await restarted.recoverPrepared();
    expect((await restarted.list()).single.id, reserved);
    expect((await db.getAllCharacters()).single.ttsVoice, 'savannah');
  });

  test('a failed partial save cannot leak its draft title into the matching hosted cache', () async {
    final original = await createCard('cache-hit.png', voice: 'savannah');
    final candidate = detachedCharacterForEditorSave(original)
      ..title = 'Committed title'
      ..ttsVoice = _voice;
    await CharacterVoiceSave(db, 'cache-hit-once', _voice, expectedVoice: 'savannah').run(() => repo.updateCharacter(candidate));
    await db.customStatement('''
      CREATE TRIGGER interrupt_cached_patch BEFORE UPDATE ON characters
      BEGIN SELECT RAISE(ABORT, 'interrupted while editing the committed revision'); END
    ''');
    final facade = CharacterFacade(db, storage, null, null, repo);
    await expectLater(facade.update(original.dbId!, {'title': 'Unsaved title'}), throwsA(isA<Exception>()));
    final detail = await facade.detail(original.dbId!);
    expect(repo.characters.single.title, 'Committed title');
    expect(detail?['title'], 'Committed title');
    expect(detail?['ttsVoice'], _voice);
    expect((await V2CardService().readCard(candidate.imagePath!))?.title, 'Committed title');
  });

  test('private member save and its receipt roll back together and reject a stale voice pick', () async {
    await db.into(db.groups).insert(GroupsCompanion.insert(id: 'group', name: 'Harbor'));
    await db.into(db.groupMembers).insert(GroupMembersCompanion.insert(id: 'member', groupId: 'group', name: 'Keeper', ttsVoice: const Value('savannah')));
    final member = CharacterCard(name: 'Keeper', ttsVoice: _voice)..dbId = 'member';
    final first = CharacterVoiceSave(db, 'member-once', _voice, expectedVoice: 'wyatt');
    await expectLater(first.run(() => saveGroupMemberCard(db, member)), throwsStateError);
    expect((await db.getGroupMembers('group')).single.ttsVoice, 'savannah');
    expect(await db.characterVoiceReceipt('member-once'), isNull);

    final fresh = CharacterVoiceSave(db, 'member-once', _voice, expectedVoice: 'savannah');
    await fresh.run(() => saveGroupMemberCard(db, member));
    final staleTextEdit = CharacterCard(name: 'Keeper', description: 'Updated notes', ttsVoice: 'savannah')..dbId = 'member';
    await saveGroupMemberCard(db, staleTextEdit, preserveVoice: true);
    await reopen();
    expect((await db.getGroupMembers('group')).single.ttsVoice, _voice);
    expect((await db.getGroupMembers('group')).single.description, 'Updated notes');
    expect((await db.characterVoiceReceipt('member-once'))?.id, 'member');
    expect(await db.getAllCharacters(), isEmpty);
  });

  test('a committed voice stays selectable and readable when the metadata rename is blocked', () async {
    final catalog = ZonosVoiceCatalog(storage.modelsDir, isReferenced: db.hasCommittedCharacterVoice, isCommitted: db.hasCommittedCharacterVoice);
    final bytes = Uint8List(192 * 4);
    final voice = await catalog.publishPrepared(
      name: 'Lantern Voice',
      reference: _reference(),
      embedding: bytes,
      owned: () => true,
      save: (voice) async {
        await Directory(p.join(catalog.directory.path, voice.id, 'metadata.json')).create();
        expect(await catalog.list(), isEmpty);
        expect(await catalog.committedEmbedding(voice.id), isNull);
        await CharacterVoiceSave(db, 'play-once', voice.id).run(() => createCard('play.png', voice: voice.id));
        return true;
      },
    );
    expect((await catalog.list()).single.id, voice?.id);
    expect(await catalog.committedEmbedding(voice!.id), bytes);
    await reopen();
    final restarted = ZonosVoiceCatalog(storage.modelsDir, isReferenced: db.hasCommittedCharacterVoice, isCommitted: db.hasCommittedCharacterVoice);
    await restarted.recoverPrepared();
    expect((await restarted.list()).single.id, voice.id);
    expect(await restarted.committedEmbedding(voice.id), bytes);
  });

  test('catalog enumeration survives promotion between reading the receipt and opening the metadata', () async {
    final initial = ZonosVoiceCatalog(storage.modelsDir);
    final voice = (await initial.publishPrepared(name: 'Promoted Voice', reference: _reference(), embedding: Uint8List(192 * 4), owned: () => true))!;
    final entry = p.join(initial.directory.path, voice.id);
    final canonical = File(p.join(entry, 'metadata.json'));
    final pending = await canonical.rename(p.join(entry, 'metadata.pending.json'));
    final reading = ZonosVoiceCatalog(storage.modelsDir, isCommitted: (id) async {
      expect(id, voice.id);
      await pending.rename(canonical.path);
      return true;
    });
    final voices = await reading.list();
    expect(voices.single.id, voice.id);
    expect(voices.single.name, 'Promoted Voice');
  });
}
