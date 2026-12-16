// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show ApplyInterceptor, QueryExecutor, QueryExecutorUser, TransactionExecutor, QueryInterceptor, Value;
import 'package:drift/native.dart';
import 'package:image/image.dart' as img;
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
import 'package:front_porch_ai/services/tts_voice_info.dart';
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

  Uint8List pixels(int width) => Uint8List.fromList(img.encodePng(img.Image(width: width, height: 13)));

  for (final staged in [false, true]) {
    test('a named voice follows a newer portrait path without losing the selection (staged $staged)', () async {
      final card = await createCard('Before.png', voice: 'savannah');
      final id = card.dbId!;
      if (staged) {
        final save = CharacterVoiceSave(db, 'initial', _voice, expectedVoice: 'savannah');
        await save.run(() => repo.updateCharacter(detachedCharacterForEditorSave(card)..ttsVoice = _voice));
      }
      final expected = (await repo.getActiveCharacterCardById(id))!;
      final local = detachedCharacterForEditorSave(expected)..ttsVoice = 'wyatt';
      final remote = detachedCharacterForEditorSave(expected);
      if (staged) {
        await repo.replacePortrait(remote, pixels(19));
      } else {
        remote.imagePath = p.join(storage.charactersDir.path, 'Changed.png');
        await File(remote.imagePath!).writeAsBytes(await V2CardService().encodeCharacterCardToPngBytes(remote, null, portraitBytes: pixels(19)));
        await repo.updateCharacterImagePathOnly(remote);
      }
      final updated = (await repo.getActiveCharacterCardById(id))!;
      expect(updated.imagePath, isNot(expected.imagePath));
      expect(sameCardValue(updated.toJson(), expected.toJson()), isTrue);
      await repo.updateCharacter(local, expectedCard: expected);
      final result = (await repo.getActiveCharacterCardById(id))!;
      expect(result.ttsVoice, 'wyatt');
      expect((await V2CardService().readCard(result.imagePath!))!.ttsVoice, 'wyatt');
      expect(img.decodePng(await File(result.imagePath!).readAsBytes())!.width, 19);
    });
  }

  test('a guarded voice edit still recreates a missing optional legacy portrait', () async {
    final original = await createCard('Missing.png', voice: 'savannah');
    final file = File(original.imagePath!);
    await file.delete();
    final facade = CharacterFacade(db, storage, null, null, repo);
    expect(await facade.update(original.dbId!, {'ttsVoice': 'wyatt'}), isTrue);
    expect((await V2CardService().readCard(file.path))!.ttsVoice, 'wyatt');
  });

  test('supplied pixels restore a missing optional portrait without losing the saved voice', () async {
    final original = await createCard('Missing.png', voice: 'savannah');
    final file = File(original.imagePath!);
    await file.delete();
    await repo.replacePortrait(original, pixels(31));
    expect(img.decodePng(await file.readAsBytes())!.width, 31);
    expect((await V2CardService().readCard(file.path))!.ttsVoice, 'savannah');
    expect((await repo.getActiveCharacterCardById(original.dbId!))!.ttsVoice, 'savannah');
  });

  Future<(_PortraitChange, CharacterRepository)> openCompetingWriter() async {
    repo.dispose();
    await db.close();
    final barrier = _PortraitChange();
    db = AppDatabase.forTesting(executor: NativeDatabase.createInBackground(databaseFile).interceptWith(barrier));
    repo = CharacterRepository(db, storage);
    await repo.whenLoaded;
    final second = AppDatabase.forReunification(databaseFile);
    final other = CharacterRepository(second, storage);
    addTearDown(() async {
      other.dispose();
      await second.close();
    });
    await other.whenLoaded;
    return (barrier, other);
  }

  test('a portrait cannot roll back a voice saved after encoding and can retry', () async {
    final original = await createCard('Legacy.png', voice: 'savannah');
    final id = original.dbId!;
    final file = File(original.imagePath!);
    final (barrier, other) = await openCompetingWriter();
    final facade = CharacterFacade(db, storage, null, null, repo);
    barrier.replace = () async {
      await other.updateCharacter(detachedCharacterForEditorSave(other.characters.single)..ttsVoice = 'wyatt');
      expect((await V2CardService().readCard(file.path))!.ttsVoice, 'wyatt');
    };
    await expectLater(repo.replacePortrait(original, pixels(29)), throwsStateError);
    expect(barrier.replace, isNull);
    expect((await facade.detail(id))!['ttsVoice'], 'wyatt');
    expect((await V2CardService().readCard(file.path))!.ttsVoice, 'wyatt');
    await repo.replacePortrait(original, pixels(29));
    expect(img.decodePng(await file.readAsBytes())!.width, 29);
    expect((await facade.detail(id))!['ttsVoice'], 'wyatt');
    expect((await V2CardService().readCard(file.path))!.ttsVoice, 'wyatt');
  });

  test('a pixel-only edit between encoding and the writer lock rejects stale bytes and can retry', () async {
    final original = await createCard('Legacy.png', voice: 'savannah');
    final id = original.dbId!;
    final file = File(original.imagePath!);
    late Uint8List newer;
    final (barrier, other) = await openCompetingWriter();
    final facade = CharacterFacade(db, storage, null, null, repo);
    barrier.replace = () async {
      await other.replacePortrait(other.characters.single, pixels(23));
      newer = await file.readAsBytes();
      expect(img.decodePng(newer)!.width, 23);
    };
    await expectLater(facade.update(id, {'ttsVoice': 'wyatt'}), throwsStateError);
    expect(barrier.replace, isNull);
    expect(await file.readAsBytes(), newer);
    expect((await facade.detail(id))!['ttsVoice'], 'savannah');
    expect(await facade.update(id, {'ttsVoice': 'wyatt'}), isTrue);
    expect((await facade.detail(id))!['ttsVoice'], 'wyatt');
    expect(img.decodePng(await file.readAsBytes())!.width, 23);
  });

  test('hosted voice Save reads a same-path legacy card from a second connection and guards its commit', () async {
    final original = await createCard('Legacy.png', voice: 'savannah');
    final id = original.dbId!;
    final second = AppDatabase.forReunification(databaseFile);
    final other = CharacterRepository(second, storage);
    addTearDown(() async {
      other.dispose();
      await second.close();
    });
    await other.whenLoaded;
    final remote = detachedCharacterForEditorSave(other.characters.single)
      ..description = 'Remote description'
      ..title = 'Remote title';
    await other.updateCharacter(remote);
    expect(remote.imagePath, original.imagePath);
    expect(repo.characters.single.title, 'Original title');
    final facade = CharacterFacade(db, storage, null, null, repo);
    expect((await facade.detail(id))!['title'], 'Remote title');
    // A second write can change PNG metadata without changing the row's
    // description, voice or path. It must invalidate the checked input.
    final stale = (await repo.getActiveCharacterCardById(id))!;
    final competing = detachedCharacterForEditorSave(remote)..title = 'Newer title';
    await other.updateCharacter(competing);
    await expectLater(repo.updateCharacter(detachedCharacterForEditorSave(stale)..ttsVoice = 'wyatt', expectedCard: stale), throwsStateError);
    expect((await facade.detail(id))!['ttsVoice'], 'savannah');
    expect((await facade.detail(id))!['title'], 'Newer title');

    final save = CharacterVoiceSave(db, 'same-path', _voice, expectedVoice: 'savannah');
    expect(await save.run(() => facade.update(id, {'ttsVoice': _voice})), isTrue);
    final latest = (await other.getActiveCharacterCardById(id))!;
    for (final card in [latest, (await V2CardService().readCard(latest.imagePath!))!]) {
      expect(card.title, 'Newer title');
      expect(card.description, 'Remote description');
      expect(card.ttsVoice, _voice);
    }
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
    final catalog = ZonosVoiceCatalog(storage.modelsDir, isReferenced: db.hasCommittedCharacterVoice, isCommitted: db.hasCommittedCharacterVoice);
    final voice = await catalog.publishPrepared(
      name: 'Lantern Voice',
      reference: _reference(),
      embedding: Uint8List(192 * 4),
      owned: () => true,
      operation: 'catalog-once',
      save: (voice) async {
        await CharacterVoiceSave(db, 'catalog-once', voice.id).run(() => createCard('catalog.png', voice: voice.id));
        return true;
      },
    );
    // Earlier versions could leave this layout after the assignment was saved.
    final id = voice!.id;
    final canonical = File(p.join(catalog.directory.path, id, 'metadata.json'));
    await canonical.rename(p.join(canonical.parent.path, 'metadata.pending.json'));
    final blocked = await Directory(canonical.path).create();
    expect((await catalog.list()).single.id, id);
    await reopen();
    final current = repo.characters.single;
    await repo.updateCharacter(current..ttsVoice = 'savannah');
    expect((await db.characterVoiceReceipt('catalog-once'))?.voice, id);
    await blocked.delete();
    final restarted = ZonosVoiceCatalog(storage.modelsDir, isReferenced: db.hasCommittedCharacterVoice, isCommitted: db.hasCommittedCharacterVoice);
    await restarted.recoverPrepared();
    expect((await restarted.list()).single.id, id);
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

  test('blocked activation preserves the previous card and keeps its reservation through retry', () async {
    final previous = await createCard('play.png', voice: 'savannah');
    final priorPng = await File(previous.imagePath!).readAsBytes();
    final pending = detachedCharacterForEditorSave(previous)..title = 'New title';
    final entered = Completer<String>();
    final unblock = Completer<void>();
    late Directory blocked;
    final catalog = ZonosVoiceCatalog(
      storage.modelsDir,
      isReferenced: db.hasCommittedCharacterVoice,
      isCommitted: db.hasCommittedCharacterVoice,
      reserveActivation: db.reserveCharacterVoiceActivation,
      releaseActivation: db.releaseCharacterVoiceActivation,
      renamePreparedMetadata: (file, destination) async {
        if (!entered.isCompleted) {
          blocked = await Directory(destination).create();
          entered.complete(p.basename(file.parent.path));
          await unblock.future;
        }
        await file.rename(destination);
      },
    );
    final bytes = Uint8List(192 * 4);
    final target = 'character:${previous.dbId}';
    const operation = 'play-once';
    Future<TtsVoiceInfo?> save() => catalog.publishPrepared(
      name: 'Lantern Voice',
      reference: _reference(),
      embedding: bytes,
      owned: () => true,
      operation: operation,
      target: target,
      save: (voice) async {
        expect(await File(p.join(catalog.directory.path, voice.id, 'metadata.json')).exists(), isTrue);
        expect(await catalog.list(), isEmpty);
        expect(await catalog.committedEmbedding(voice.id), isNull);
        pending.ttsVoice = voice.id;
        await CharacterVoiceSave(db, operation, voice.id, expectedVoice: 'savannah').run(() => repo.updateCharacter(pending));
        return true;
      },
    );
    final first = expectLater(save(), throwsA(isA<VoiceActivationPending>()));
    final reserved = await entered.future;
    final facade = CharacterFacade(db, storage, null, null, repo);
    final folders = FolderService(db);
    addTearDown(folders.dispose);
    final library = CharacterLibraryFacade(repo, folders, storage);
    final stale = detachedCharacterForEditorSave(previous)..title = 'Competing edit';
    try {
      expect((await facade.detail(previous.dbId!))?['ttsVoice'], 'savannah');
      expect((await library.exportPng(previous.dbId!))?.bytes, priorPng);
      expect(await db.characterVoiceReceipt(operation), isNull);
      await expectLater(repo.updateCharacter(stale), throwsStateError);
      await expectLater(repo.replacePortrait(stale, priorPng), throwsStateError);
    } finally {
      unblock.complete();
      await first;
    }
    final otherProcessView = ZonosVoiceCatalog(storage.modelsDir, isReferenced: db.hasCommittedCharacterVoice, isCommitted: db.hasCommittedCharacterVoice);
    await otherProcessView.recoverPrepared();
    expect(await blocked.exists(), isTrue);
    expect(await File(p.join(blocked.parent.path, 'reference.wav')).exists(), isTrue);
    expect(await otherProcessView.list(), isEmpty);
    expect(await catalog.list(), isEmpty);
    expect((await facade.detail(previous.dbId!))?['ttsVoice'], 'savannah');
    await expectLater(repo.updateCharacter(stale), throwsStateError);
    await blocked.delete();
    final saved = await save();
    expect(saved?.id, reserved);
    expect(await File(previous.imagePath!).readAsBytes(), priorPng);
    expect((await db.characterVoiceReceipt(operation))?.voice, reserved);
    await reopen();
    final restarted = ZonosVoiceCatalog(storage.modelsDir, isReferenced: db.hasCommittedCharacterVoice, isCommitted: db.hasCommittedCharacterVoice);
    await restarted.recoverPrepared();
    expect((await restarted.list()).single.id, reserved);
    expect((await repo.getActiveCharacterCardById(previous.dbId!))?.ttsVoice, reserved);
  });

  test('Clear hides a take before releasing the editor fence and remains hidden across restart', () async {
    final previous = await createCard('clear.png', voice: 'savannah');
    final target = 'character:${previous.dbId}';
    const operation = 'clear-once';
    const scope = 'origin-scope';
    late String id;
    var interruptRelease = true;

    Future<void> release(String key) async {
      expect(await Directory(p.join(storage.modelsDir.path, 'zonos3-voices-v1', id)).exists(), isFalse);
      await db.releaseCharacterVoiceActivation(key);
      if (interruptRelease) throw const FileSystemException('injected interruption after database release');
    }

    ZonosVoiceCatalog open({bool block = false}) => ZonosVoiceCatalog(
      storage.modelsDir,
      isReferenced: db.hasCommittedCharacterVoice,
      isCommitted: db.hasCommittedCharacterVoice,
      reserveActivation: db.reserveCharacterVoiceActivation,
      currentActivation: db.pendingCharacterVoiceOperation,
      releaseActivation: release,
      renamePreparedMetadata: block
          ? (file, destination) async {
              id = p.basename(file.parent.path);
              throw const FileSystemException('injected activation denial');
            }
          : null,
    );

    final catalog = open(block: true);
    await expectLater(
      catalog.publishPrepared(
        name: 'Lantern voice',
        reference: _reference(),
        embedding: Uint8List(192 * 4),
        owned: () => true,
        operation: operation,
        scope: scope,
        target: target,
        resume: (owner: 'owner', draft: 'draft', take: 'take'),
        save: (_) async => fail('The blocked voice must not be written.'),
      ),
      throwsA(isA<VoiceActivationPending>()),
    );
    expect(await db.pendingCharacterVoiceOperation(target), operation);
    expect((await catalog.pendingFor('owner', target, operation))?.take, 'take');

    await expectLater(catalog.abandonPrepared(scope), throwsA(isA<FileSystemException>()));
    expect(await db.pendingCharacterVoiceOperation(target), isNull);
    final discarded = Directory(p.join(catalog.directory.path, '.discarded-$id'));
    expect(await discarded.exists(), isTrue);
    expect(await catalog.list(), isEmpty);

    interruptRelease = false;
    await reopen();
    final restarted = open();
    expect(await restarted.pendingFor('owner', target, operation), isNull);
    expect(await restarted.retryPrepared(operation, target, (_) async => fail('A late retry must never restore a cleared voice.'), () => true), isNull);
    expect(await discarded.exists(), isFalse);
    expect((await repo.getActiveCharacterCardById(previous.dbId!))?.ttsVoice, 'savannah');
  });

  test('a retry checks the staged WAV before changing the saved voice', () async {
    const operation = 'incomplete-voice';
    final previous = await createCard('intact.png', voice: 'savannah');
    final target = 'character:${previous.dbId}';
    late File reference;
    ZonosVoiceCatalog open({bool block = false}) => ZonosVoiceCatalog(
      storage.modelsDir,
      isReferenced: db.hasCommittedCharacterVoice,
      isCommitted: db.hasCommittedCharacterVoice,
      reserveActivation: db.reserveCharacterVoiceActivation,
      currentActivation: db.pendingCharacterVoiceOperation,
      releaseActivation: db.releaseCharacterVoiceActivation,
      renamePreparedMetadata: block
          ? (file, _) async {
              reference = File(p.join(file.parent.path, 'reference.wav'));
              throw const FileSystemException('injected activation denial');
            }
          : null,
    );
    final catalog = open(block: true);
    await expectLater(
      catalog.publishPrepared(
        name: 'Lantern voice',
        reference: _reference(),
        embedding: Uint8List(192 * 4),
        owned: () => true,
        operation: operation,
        target: target,
        resume: (owner: 'owner', draft: 'draft', take: 'take'),
        save: (_) async => fail('The blocked voice must not be written.'),
      ),
      throwsA(isA<VoiceActivationPending>()),
    );

    await reference.writeAsBytes([1, 2, 3]);
    final restarted = open();
    await expectLater(
      restarted.retryPrepared(operation, target, (_) async => fail('Damaged voice assets must not be activated.'), () => true),
      throwsStateError,
    );
    expect(await db.pendingCharacterVoiceOperation(target), operation);
    expect(await db.characterVoiceReceipt(operation), isNull);
    expect((await repo.getActiveCharacterCardById(previous.dbId!))?.ttsVoice, 'savannah');
  });

  test('a writer paused after activation cannot commit once another process clears its lease', () async {
    final previous = await createCard('paused.png', voice: 'savannah');
    final original = await File(previous.imagePath!).readAsBytes();
    final target = 'character:${previous.dbId}';
    const operation = 'cleared-between-activation-and-save';
    final catalog = ZonosVoiceCatalog(
      storage.modelsDir,
      isReferenced: db.hasCommittedCharacterVoice,
      isCommitted: db.hasCommittedCharacterVoice,
      reserveActivation: db.reserveCharacterVoiceActivation,
      currentActivation: db.pendingCharacterVoiceOperation,
      releaseActivation: db.releaseCharacterVoiceActivation,
      renamePreparedMetadata: (file, destination) async {
        await file.rename(destination);
        expect(await db.pendingCharacterVoiceOperation(target), operation);
        await db.releaseCharacterVoiceActivation(operation);
      },
    );
    await expectLater(
      catalog.publishPrepared(
        name: 'Paused voice',
        reference: _reference(),
        embedding: Uint8List(192 * 4),
        owned: () => true,
        operation: operation,
        target: target,
        save: (voice) async {
          final edited = detachedCharacterForEditorSave(previous)
            ..title = 'This must not be written'
            ..ttsVoice = voice.id;
          await CharacterVoiceSave(db, operation, voice.id, expectedVoice: 'savannah', activationTarget: target).run(() => repo.updateCharacter(edited));
          return true;
        },
      ),
      throwsA(predicate((Object error) => error.toString().contains('was cleared or expired'))),
    );
    final saved = await repo.getActiveCharacterCardById(previous.dbId!);
    expect(saved?.title, previous.title);
    expect(saved?.ttsVoice, 'savannah');
    expect(await File(saved!.imagePath!).readAsBytes(), original);
    expect(await db.characterVoiceReceipt(operation), isNull);
    expect(await catalog.list(), isEmpty);
  });

  test('a committed matching voice does not keep an editor fenced after an interrupted assignment', () async {
    final previous = await createCard('dedup.png', voice: 'savannah');
    final target = 'character:${previous.dbId}';
    const operation = 'deduplicated-voice';
    final catalog = ZonosVoiceCatalog(
      storage.modelsDir,
      isReferenced: db.hasCommittedCharacterVoice,
      isCommitted: db.hasCommittedCharacterVoice,
      reserveActivation: db.reserveCharacterVoiceActivation,
      currentActivation: db.pendingCharacterVoiceOperation,
      releaseActivation: db.releaseCharacterVoiceActivation,
    );
    final reference = _reference();
    final embedding = Uint8List(192 * 4);
    final existing = (await catalog.publishPrepared(name: 'Existing voice', reference: reference, embedding: embedding, owned: () => true))!;

    await expectLater(
      catalog.publishPrepared(
        name: 'Matching voice',
        reference: reference,
        embedding: embedding,
        owned: () => true,
        operation: operation,
        target: target,
        save: (_) async => fail('A matching voice requires the reuse writer.'),
        reuse: (voice) async {
          expect(voice.id, existing.id);
          expect(await db.pendingCharacterVoiceOperation(target), isNull);
          throw const FileSystemException('interrupted before assigning the existing voice');
        },
      ),
      throwsA(isA<FileSystemException>()),
    );
    await reopen();
    expect(await db.pendingCharacterVoiceOperation(target), isNull);
    expect(await db.characterVoiceReceipt(operation), isNull);
    expect((await catalog.list()).single.id, existing.id);
    final edited = detachedCharacterForEditorSave((await repo.getActiveCharacterCardById(previous.dbId!))!)..title = 'Still editable';
    await repo.updateCharacter(edited);
    expect((await repo.getActiveCharacterCardById(previous.dbId!))?.title, 'Still editable');
  });

  test('a Create receipt replays the same request and rejects a different adopted form', () async {
    const operation = 'one-create-claim';
    final save = CharacterVoiceSave(db, operation, _voice, createFingerprint: 'first-intent');
    final created = await save.run(() => createCard('original-create.png', voice: _voice));
    await reopen();
    expect((await db.characterVoiceReceipt(operation, createFingerprint: 'first-intent'))?.id, created.dbId);
    await expectLater(db.characterVoiceReceipt(operation, createFingerprint: 'different-intent'), throwsStateError);
    expect((await db.getAllCharacters()).single.id, created.dbId);
  });

  test('catalog enumeration survives promotion between reading the receipt and opening the metadata', () async {
    final initial = ZonosVoiceCatalog(storage.modelsDir);
    final voice = (await initial.publishPrepared(name: 'Promoted Voice', reference: _reference(), embedding: Uint8List(192 * 4), owned: () => true))!;
    final entry = p.join(initial.directory.path, voice.id);
    final canonical = File(p.join(entry, 'metadata.json'));
    final pending = await canonical.rename(p.join(entry, 'metadata.pending.json'));
    final reading = ZonosVoiceCatalog(
      storage.modelsDir,
      isCommitted: (id) async {
        expect(id, voice.id);
        await pending.rename(canonical.path);
        return true;
      },
    );
    final voices = await reading.list();
    expect(voices.single.id, voice.id);
    expect(voices.single.name, 'Promoted Voice');
  });

  test('private-member edits keep the original assignment while voice activation needs a retry', () async {
    await db.into(db.groups).insert(GroupsCompanion.insert(id: 'group', name: 'Harbor'));
    await db.into(db.groupMembers).insert(GroupMembersCompanion.insert(id: 'member', groupId: 'group', name: 'Keeper', ttsVoice: const Value('savannah')));
    await db.into(db.groupMembers).insert(GroupMembersCompanion.insert(id: 'other', groupId: 'group', name: 'Archivist', ttsVoice: const Value('wyatt')));
    const operation = 'member-activation';
    const target = 'member:member';
    late Directory blocked;
    var blockRename = true;
    final catalog = ZonosVoiceCatalog(
      storage.modelsDir,
      isReferenced: db.hasCommittedCharacterVoice,
      isCommitted: db.hasCommittedCharacterVoice,
      reserveActivation: db.reserveCharacterVoiceActivation,
      releaseActivation: db.releaseCharacterVoiceActivation,
      renamePreparedMetadata: (file, destination) async {
        if (blockRename) blocked = await Directory(destination).create();
        await file.rename(destination);
      },
    );
    Future<TtsVoiceInfo?> save() => catalog.publishPrepared(
      name: 'Keeper voice',
      reference: _reference(),
      embedding: Uint8List(192 * 4),
      owned: () => true,
      operation: operation,
      target: target,
      save: (voice) async {
        final edit = CharacterCard(name: 'Keeper', ttsVoice: voice.id)..dbId = 'member';
        await CharacterVoiceSave(db, operation, voice.id, expectedVoice: 'savannah').run(() => saveGroupMemberCard(db, edit));
        return true;
      },
    );
    await expectLater(save(), throwsA(isA<VoiceActivationPending>()));
    final unchanged = await db.getGroupMembers('group');
    expect(unchanged.map((member) => member.ttsVoice).toSet(), {'savannah', 'wyatt'});
    expect(await db.characterVoiceReceipt(operation), isNull);
    final stale = CharacterCard(name: 'Keeper', description: 'Competing edit')..dbId = 'member';
    await expectLater(saveGroupMemberCard(db, stale, preserveVoice: true), throwsStateError);

    blockRename = false;
    final id = p.basename(blocked.parent.path);
    await blocked.delete();
    expect((await save())?.id, id);
    await reopen();
    final restored = await db.getGroupMembers('group');
    expect(restored.singleWhere((member) => member.id == 'member').ttsVoice, id);
    expect(restored.singleWhere((member) => member.id == 'other').ttsVoice, 'wyatt');
    expect((await db.characterVoiceReceipt(operation))?.voice, id);
    expect(await db.getAllCharacters(), isEmpty);
  });
}

class _PortraitChange extends QueryInterceptor {
  Future<void> Function()? replace;

  @override
  Future<bool> ensureOpen(QueryExecutor executor, QueryExecutorUser user) async {
    // The card writer prepared its PNG but has not acquired the SQLite lock.
    if (executor is TransactionExecutor) {
      final change = replace;
      replace = null;
      await change?.call();
    }
    return super.ensureOpen(executor, user);
  }
}
