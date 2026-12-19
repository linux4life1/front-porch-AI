// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show ApplyInterceptor, QueryExecutor, QueryInterceptor, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/database/character_image_revision_receipts.dart';
import 'package:front_porch_ai/database/character_voice_receipts.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/bot_card.dart';
import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/models/zonos_accent.dart';
import 'package:front_porch_ai/services/character_repository.dart';
import 'package:front_porch_ai/services/character_store/character_editor_write.dart';
import 'package:front_porch_ai/services/character_store/character_image_path.dart';
import 'package:front_porch_ai/services/group_member_card_save.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/tts/voice_creation/voice_creation.dart';
import 'package:front_porch_ai/services/tts/voice_creation/voice_draft_pool.dart';
import 'package:front_porch_ai/services/tts/voice_creation/voice_creation_models.dart' show voiceDesignerModelRevision;
import 'package:front_porch_ai/services/tts/zonos_engine.dart';
import 'package:front_porch_ai/services/tts/zonos_voice_catalog.dart';
import 'package:front_porch_ai/services/v2_card_service.dart';
import 'package:front_porch_ai/services/web/facade/character_authoring_facade.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

const _operation = 'abrupt-voice-save';
const _orphanId = '00000000-0000-4000-8000-000000000001';
const _voiceName = 'Harbor voice';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late StorageService storage;
  late AppDatabase db;
  late CharacterRepository repo;

  final rootOverride = Platform.environment['FPAI_SHUTDOWN_TEST_ROOT'];
  final phase = Platform.environment['FPAI_SHUTDOWN_TEST_PHASE'];
  final target = Platform.environment['FPAI_SHUTDOWN_TEST_TARGET'];
  final blockScratch = Platform.environment['FPAI_ACTIVATION_FAULT'] == 'scratch';
  final member = target == 'member';
  final media = target == 'portrait' || target == 'import';
  _ShutdownBarrier? barrier;
  const editor = 'isolated shutdown editor';
  final choice = (draft: '00000000-0000-4000-8000-000000000003', take: '00000000-0000-4000-8000-000000000004', name: '🦜' * 80);
  final retryKey = sha256.convert(utf8.encode(jsonEncode([editor, choice.draft, choice.take]))).toString();
  final retryScope = sha256.convert(utf8.encode(jsonEncode([editor, choice.draft]))).toString();
  final ownerKey = sha256.convert(utf8.encode(editor)).toString();

  String activationTarget() => member ? 'member:member' : 'character:${repo.characters.single.dbId}';

  Future<void> open({QueryInterceptor? interceptor}) async {
    final file = File(p.join(root.path, 'library.sqlite'));
    db = interceptor == null
        ? AppDatabase.forReunification(file)
        : AppDatabase.forTesting(
            executor: NativeDatabase.createInBackground(file, setup: (db) => db.execute('PRAGMA synchronous = FULL')).interceptWith(interceptor),
          );
    repo = CharacterRepository(db, storage);
    await repo.whenLoaded;
  }

  Future<void> close() async {
    repo.dispose();
    await db.close();
  }

  Future<void> original() async {
    if (member) {
      await db.into(db.groups).insert(GroupsCompanion.insert(id: 'group', name: 'Harbor'));
      await db
          .into(db.groupMembers)
          .insert(GroupMembersCompanion.insert(id: 'member', groupId: 'group', name: 'Harbor Keeper', ttsVoice: const Value('savannah')));
      return;
    }
    await repo.saveNewCharacter(
      CharacterCard(name: 'Harbor Keeper', title: 'Before', imagePath: p.join(storage.charactersDir.path, 'keeper.png'), ttsVoice: 'savannah'),
      null,
    );
  }

  ZonosVoiceCatalog catalog() => ZonosVoiceCatalog(storage.modelsDir, isReferenced: db.hasCommittedCharacterVoice, isCommitted: db.hasCommittedCharacterVoice);

  Future<void> saveVoice() async {
    final edit = member ? (CharacterCard(name: 'Harbor Keeper')..dbId = 'member') : detachedCharacterForEditorSave(repo.characters.single);
    edit.title = 'After';
    await catalog().publishPrepared(
      name: _voiceName,
      reference: _reference(),
      embedding: Uint8List(192 * 4),
      owned: () => true,
      operation: _operation,
      save: (voice) async {
        edit.ttsVoice = voice.id;
        await CharacterVoiceSave(db, _operation, voice.id, expectedVoice: 'savannah').run(() async {
          if (member) {
            await saveGroupMemberCard(db, edit);
          } else {
            await repo.updateCharacter(edit);
          }
        });
        if (member && phase == 'after-commit') await _waitForKill(root);
        return true;
      },
    );
  }

  Directory revisions() => Directory(p.join(storage.charactersDir.path, characterVoiceRevisionDirectory));

  Future<void> updateMedia() async {
    final card = repo.characters.single;
    final pixels = img.encodePng(img.Image(width: 11, height: 13));
    if (target == 'portrait') {
      expect(await CharacterAuthoringFacade(repo, storage).attachPortrait(card.dbId!, pixels), isTrue);
    } else {
      final source = File(p.join(root.path, 'replacement.png'));
      final imported = detachedCharacterForEditorSave(card)..title = 'Imported';
      await source.writeAsBytes(await V2CardService().encodeCharacterCardToPngBytes(imported, null, portraitBytes: pixels));
      expect((await repo.importCharacter(source, forceReplaceTarget: card))?.dbId, card.dbId);
    }
  }

  setUp(() async {
    root = rootOverride == null ? await Directory.systemTemp.createTemp('fpai-voice-shutdown-') : Directory(rootOverride);
    storage = StorageService.sandbox(root.path);
    await storage.initialized;
    barrier = phase == 'before-commit' || phase == 'after-commit' ? _ShutdownBarrier(root, phase!, member: member, armed: !media) : null;
    await open(interceptor: barrier);
  });

  tearDown(() async {
    await close();
    storage.dispose();
    if (rootOverride == null) await root.delete(recursive: true);
  });

  if (rootOverride != null) {
    if (phase case 'durable-prepare' || 'durable-compete' || 'durable-retry') {
      test('durable activation fences other processes and lets a fresh service retry', () async {
        Future<String?> savedVoice() async => member ? (await db.getGroupMembers('group')).single.ttsVoice : repo.characters.single.ttsVoice;
        if (phase == 'durable-prepare') {
          await original();
          Future<void> block(String path) async {
            await Directory(path).create();
            await File(p.join(root.path, 'activation-path')).writeAsString(path, flush: true);
          }

          final blocked = ZonosVoiceCatalog(
            storage.modelsDir,
            isReferenced: db.hasCommittedCharacterVoice,
            isCommitted: db.hasCommittedCharacterVoice,
            reserveActivation: (target, operation, expiry) async {
              await db.reserveCharacterVoiceActivation(target, operation, expiry);
              if (blockScratch) {
                final catalog = Directory(p.join(storage.modelsDir.path, 'zonos3-voices-v1'));
                final stage = await catalog.list().where((child) => child is Directory && p.basename(child.path).startsWith('zonos-ref-')).single;
                await block(p.join(stage.path, 'metadata.activation.json'));
              }
            },
            releaseActivation: db.releaseCharacterVoiceActivation,
            renamePreparedMetadata: (source, path) async {
              if (!blockScratch) await block(path);
              await source.rename(path);
            },
          );
          await expectLater(
            blocked.publishPrepared(
              name: choice.name,
              reference: _reference(),
              embedding: Uint8List(192 * 4),
              owned: () => true,
              operation: retryKey,
              scope: retryScope,
              target: activationTarget(),
              resume: (owner: ownerKey, draft: choice.draft, take: choice.take),
              provenance: {'provider': 'qwen', 'modelRevision': voiceDesignerModelRevision, 'seed': 42, 'script': voiceCreationScript},
              save: (_) async => fail('A blocked rename must never start the writer.'),
            ),
            throwsA(isA<VoiceActivationPending>()),
          );
          expect(await savedVoice(), 'savannah');
          expect(await db.characterVoiceReceipt(retryKey), isNull);
          await _waitForKill(root);
        } else if (phase == 'durable-compete') {
          expect(await savedVoice(), 'savannah');
          expect(await db.characterVoiceReceipt(retryKey), isNull);
          if (member) {
            final editor = CharacterCard(name: 'Keeper', description: 'Competing edit')..dbId = 'member';
            await expectLater(saveGroupMemberCard(db, editor, preserveVoice: true), throwsA(isA<CharacterVoiceActivationConflict>()));
            await expectLater(db.deleteGroupMember('member'), throwsA(isA<CharacterVoiceActivationConflict>()));
            await expectLater(db.deleteGroupById('group'), throwsA(isA<CharacterVoiceActivationConflict>()));
          } else {
            final current = repo.characters.single;
            final stale = detachedCharacterForEditorSave(current)..title = 'Competing edit';
            final previousBytes = await File(current.imagePath!).readAsBytes();
            await expectLater(repo.updateCharacter(stale), throwsA(isA<CharacterVoiceActivationConflict>()));
            await expectLater(repo.replacePortrait(stale, previousBytes), throwsA(isA<CharacterVoiceActivationConflict>()));
            await expectLater(repo.setPrimeAvatar(current.dbId!, 2), throwsA(isA<CharacterVoiceActivationConflict>()));
            final pixels = Uint8List.fromList(img.encodePng(img.Image(width: 11, height: 13)));
            await expectLater(repo.addAvatar(current.dbId!, current.name, pixels, 'test'), throwsA(isA<CharacterVoiceActivationConflict>()));
            await expectLater(
              repo.batchMedia.addExpressionAvatars(current.dbId!, current.name, [(bytes: pixels, label: 'neutral'), (bytes: pixels, label: 'joy')]),
              throwsA(isA<CharacterVoiceActivationConflict>()),
            );
            expect(await repo.getAvatarImages(current.dbId!), isEmpty);
            expect(await File(current.imagePath!).readAsBytes(), previousBytes);
          }
        } else {
          final blocked = Directory(await File(p.join(root.path, 'activation-path')).readAsString());
          final expected = p.basename(blocked.parent.path);
          await blocked.delete();
          final runtime = _PreviewRenderer(storage, db);
          final creator = VoiceCreation(
            modelDirectory: () => storage.modelsDir,
            renderer: runtime,
            liveSpeech: () => false,
            onChanged: () {},
            saveDatabase: () => db,
          );
          addTearDown(creator.dispose);
          expect(await creator.pendingSave('other editor', activationTarget()), isNull);
          expect(await creator.pendingSave(editor, 'character:another'), isNull);
          final restored = await creator.pendingSave(editor, activationTarget());
          expect(restored, choice);
          final resumedCatalog = await runtime.voiceCatalog();
          expect(await resumedCatalog.occupancy, (total: 1, reserved: 1));
          Future<Uint8List> preview(String owner, String target, {String? id}) =>
              creator.audition(owner, choice.draft, choice.take, null, preview: id, target: target);
          await expectLater(preview('another author', activationTarget()), throwsStateError);
          await expectLater(preview(editor, 'character:another'), throwsStateError);
          // Stop while the recovered audio is still being checked on disk.
          final cancelled = expectLater(preview(editor, activationTarget()), throwsA(isA<VoiceGenerationInterrupted>()));
          await creator.cancel(editor, choice.draft, choice.take);
          await cancelled;
          expect(runtime.rendered, 0);
          expect(await preview(editor, activationTarget(), id: 'retry'), [11, 22]);
          expect(runtime.rendered, 1);
          expect(await db.characterVoiceReceipt(retryKey), isNull);
          expect(await savedVoice(), 'savannah');
          await creator.cancel(editor, restored!.draft, restored.take);
          expect(await creator.pendingSave(editor, activationTarget()), restored);
          final voice = await creator.save(
            editor,
            restored,
            (voice) async {
              if (member) {
                final edit = CharacterCard(name: 'Keeper', ttsVoice: voice)..dbId = 'member';
                await saveGroupMemberCard(db, edit);
              } else {
                final edit = detachedCharacterForEditorSave(repo.characters.single)..ttsVoice = voice;
                await repo.updateCharacter(edit);
              }
              return voice;
            },
            target: activationTarget(),
            expectedVoice: 'savannah',
            saved: (_) => true,
            replay: (receipt) => receipt.voice,
          );
          expect(voice, expected);
          expect(await resumedCatalog.occupancy, (total: 1, reserved: 0));
          await expectLater(preview(editor, activationTarget()), throwsStateError);
          expect(await db.characterVoiceReceipt(retryKey), isNotNull);
          expect(await savedVoice(), expected);
          await db.checkCharacterVoiceActivation(activationTarget(), null);
          expect(await creator.pendingSave(editor, activationTarget()), isNull);
          final listed = await catalog().list();
          expect(listed.single.id, expected);
          expect(listed.single.name, choice.name);
          expect(await File(p.join(catalog().directory.path, expected, 'embedding.bin')).length(), 192 * 4);
        }
      });
      return;
    }
    if (phase == 'before-commit' || phase == 'after-commit') {
      test('publish a card and wait at the requested shutdown boundary', () async {
        await original();
        if (member) {
          expect((await db.getGroupMembers('group')).single.ttsVoice, 'savannah');
        } else {
          expect(repo.characters.single.title, 'Before');
        }
        expect(await db.characterVoiceReceipt(_operation), isNull);
        await saveVoice();
        if (media) {
          final path = repo.characters.single.imagePath!;
          await File(p.join(root.path, 'previous-path')).writeAsString(path, flush: true);
          await File(path).copy(p.join(root.path, 'previous-png'));
          barrier!.armed = true;
          await updateMedia();
        }
        fail('The external driver must kill this process while publication is suspended.');
      });
    } else {
      test('reopen the killed writer library and verify or retry its Save', () async {
        final committed = phase == 'verify-after';
        if (media) {
          final previous = await File(p.join(root.path, 'previous-path')).readAsString();
          final before = await File(p.join(root.path, 'previous-png')).readAsBytes();
          final current = repo.characters.single;
          expect(await File(previous).readAsBytes(), before);
          expect(current.imagePath == previous, !committed);
          expect(await revisions().list().length, committed ? 2 : 1);
          if (!committed) await updateMedia();
          final reopened = (await repo.getActiveCharacterCardById(current.dbId!))!;
          final saved = (await V2CardService().readCard(reopened.imagePath!))!;
          expect(saved.ttsVoice, (await db.characterVoiceReceipt(_operation))?.voice);
          expect(saved.title, target == 'import' ? 'Imported' : 'After');
          expect(img.decodePng(await File(reopened.imagePath!).readAsBytes())?.width, 11);
          expect(await File(previous).readAsBytes(), before);
          return;
        }
        if (member) {
          expect((await db.getGroupMembers('group')).single.ttsVoice, committed ? startsWith('zonos-ref-') : 'savannah');
          expect(repo.characters, isEmpty);
        } else {
          expect(repo.characters.single.title, committed ? 'After' : 'Before');
          expect(await revisions().list().length, committed ? 1 : 0);
        }
        final before = await db.characterVoiceReceipt(_operation);
        final restarted = catalog();
        await restarted.recoverPrepared();
        if (committed) {
          expect(before?.id, member ? 'member' : repo.characters.single.dbId);
          expect((await restarted.list()).single.id, before?.voice);
        } else {
          expect(before, isNull);
          expect(await restarted.list(), isEmpty);
          await saveVoice();
        }
        final receipt = (await db.characterVoiceReceipt(_operation))!;
        if (member) {
          expect(receipt.id, 'member');
          expect((await db.getGroupMembers('group')).single.ttsVoice, receipt.voice);
          expect(await db.getAllCharacters(), isEmpty);
        } else {
          final saved = (await repo.getActiveCharacterCardById(receipt.id))!;
          expect(saved.ttsVoice, receipt.voice);
          expect((await V2CardService().readCard(saved.imagePath!))?.ttsVoice, receipt.voice);
          expect((await db.getAllCharacters()).single.id, receipt.id);
        }
        expect((await restarted.list()).single.id, receipt.voice);
      });
    }
    return;
  }

  test('a failed expression batch rolls back its files and preserves the existing avatar', () async {
    await original();
    final current = repo.characters.single;
    final id = current.dbId!;
    final pixels = Uint8List.fromList(img.encodePng(img.Image(width: 11, height: 13)));
    final existing = await repo.addAvatar(id, current.name, pixels, 'existing');
    Future<Set<String>> paths() =>
        storage.charactersDir.list(recursive: true).where((path) => path is File && path.path.endsWith('.png')).map((file) => file.path).toSet();
    final before = await paths();
    await db.customStatement(
      "CREATE TRIGGER reject_expression_fixture BEFORE INSERT ON avatar_images "
      "WHEN NEW.label = 'abort' BEGIN SELECT RAISE(ABORT, 'fixture second insert'); END",
    );
    await expectLater(
      repo.batchMedia.addExpressionAvatars(id, current.name, [(bytes: pixels, label: 'first'), (bytes: pixels, label: 'abort')]),
      throwsA(predicate((Object error) => error.toString().contains('fixture second insert'))),
    );
    expect((await repo.getAvatarImages(id)).single.id, existing);
    expect(await paths(), before);
  });

  test('reopen removes abandoned card and catalog staging while preserving published and legacy PNGs', () async {
    await original();
    await saveVoice();
    final first = repo.characters.single;
    final published = File(first.imagePath!);
    final bytes = await published.readAsBytes();
    final supersedingEdit = detachedCharacterForEditorSave(first)..title = 'Newer';
    await repo.updateCharacter(supersedingEdit);

    // A stale pending marker must not delete an image that was ever committed,
    // even when readers have since acquired different revisions.
    final marker = await File(p.join(published.parent.path, '.pending')).create();
    final abandoned = await Directory(p.join(revisions().path, _orphanId)).create();
    await File(p.join(abandoned.path, '.pending')).create();
    await File(p.join(abandoned.path, 'keeper.png')).writeAsBytes(bytes);
    final partial = await Directory(p.join(revisions().path, '.writing-$_orphanId')).create();
    final legacy = await revisions().createTemp('unrelated-');
    final voicePartial = await catalog().directory.createTemp('.voice-');
    await File(p.join(voicePartial.path, 'reference.wav')).writeAsBytes([1, 2, 3]);

    await close();
    await open();
    await catalog().recoverPrepared();
    expect(await published.readAsBytes(), bytes);
    expect(await marker.exists(), isFalse);
    expect(await abandoned.exists(), isFalse);
    expect(await partial.exists(), isFalse);
    expect(await legacy.exists(), isTrue);
    expect(await voicePartial.exists(), isFalse);
    expect(repo.characters.single.title, 'Newer');
    expect((await catalog().list()).single.id, first.ttsVoice);
  });

  test('more than eight committed voices release their editor slots and still replay exactly once', () async {
    await original();
    final drafts = VoiceDraftPool();
    final runtime = ZonosEngine(
      storage,
      isVoiceReferenced: db.hasCommittedCharacterVoice,
      isVoiceCommitted: db.hasCommittedCharacterVoice,
      reserveVoiceActivation: db.reserveCharacterVoiceActivation,
      releaseVoiceActivation: db.releaseCharacterVoiceActivation,
    );
    final creator = VoiceCreation(
      modelDirectory: () => storage.modelsDir,
      renderer: runtime,
      liveSpeech: () => false,
      onChanged: () {},
      saveDatabase: () => db,
      drafts: drafts,
    );
    addTearDown(creator.dispose);
    await creator.refresh();
    for (var i = 0; i < 10; i++) {
      final draft = '00000000-0000-4000-8000-00000000001$i';
      final selection = (draft: draft, take: choice.take, name: 'Station $i');
      final take = VoiceTake(VoiceDesigner.moss, _reference(), i)..embedding = Uint8List(192 * 4);
      drafts.open(editor, draft, create: true).takes[choice.take] = take;
      int writes = 0;
      Future<bool> save() => creator.save(
        editor,
        selection,
        (voice) async {
          writes++;
          await repo.updateCharacter(detachedCharacterForEditorSave(repo.characters.single)..ttsVoice = voice);
          return true;
        },
        saved: (ok) => ok,
        replay: (_) => true,
        expectedVoice: repo.characters.single.ttsVoice,
        target: activationTarget(),
      );
      expect(await save(), isTrue);
      expect(drafts[draft], isNull);
      expect(drafts.memoryBytes, 0);
      expect(await save(), isTrue);
      expect(writes, 1);
    }
  });

  test('repeated editor saves bound receipted snapshots and delete retires the last pair', () async {
    await original();
    await saveVoice();
    final prior = <File>[];
    for (var i = 0; i < 5; i++) {
      final card = detachedCharacterForEditorSave(repo.characters.single)..description = 'Edit $i';
      prior.add(File(card.imagePath!));
      await repo.updateCharacter(card);
      expect(await prior.last.exists(), isTrue);
      expect(await revisions().list().length, 2);
    }
    // Simulate interruption after retiring the PNG but before rmdir.
    final retired = await Directory(p.join(revisions().path, _orphanId)).create();
    await db.recordCharacterImageRevision(_orphanId);
    await close();
    await open();
    expect(await retired.exists(), isFalse);
    expect(await prior.first.exists(), isFalse);
    expect(await prior.last.exists(), isTrue);
    expect(await db.customSelect('SELECT * FROM character_image_revision_receipts').get(), hasLength(2));
    final current = repo.characters.single;
    expect(current.description, 'Edit 4');
    await repo.deleteCharacter(current);
    expect(await revisions().list().isEmpty, isTrue);
    expect(await db.customSelect('SELECT * FROM character_image_revision_receipts').get(), isEmpty);
  });

  test('upgrading a v77 library adds revision receipts and preserves the existing saved card', () async {
    await original();
    await saveVoice();
    final before = repo.characters.single;
    await db.customStatement('DROP TABLE character_image_revision_receipts');
    await db.customStatement('PRAGMA user_version = 77');

    await close();
    await open();
    expect(repo.characters.single.imagePath, before.imagePath);
    expect((await db.characterVoiceReceipt(_operation))?.voice, before.ttsVoice);
    final edit = detachedCharacterForEditorSave(before)..title = 'After migration';
    await repo.updateCharacter(edit);
    expect(edit.imagePath, isNot(before.imagePath));
    expect((await V2CardService().readCard(edit.imagePath!))?.title, 'After migration');
  });

  test('adding a Bot during startup waits for the repository snapshot and retains its in-memory extensions', () async {
    await close();
    final releaseLoad = Completer<void>();
    CharacterRepository.debugPauseLoad = () => releaseLoad.future;
    db = AppDatabase.forReunification(File(p.join(root.path, 'library.sqlite')));
    repo = CharacterRepository(db, storage);
    CharacterRepository.debugPauseLoad = null;
    final bot = CharacterCard(name: 'Track Coach')..setBotCard(true, 'Offer one prompt.');
    final save = repo.addCharacter(bot);
    try {
      await Future<void>.delayed(Duration.zero);
      expect(bot.dbId, isNull);
    } finally {
      releaseLoad.complete();
      await save;
    }
    expect(repo.characters.single, same(bot));
    expect(repo.characters.single.frontPorchExtensions, same(bot.frontPorchExtensions));
  });
}

// Exercise real reservation lookup on a fresh process without requiring the
// model pack. Only the final native synthesis call is replaced.
class _PreviewRenderer extends ZonosEngine {
  _PreviewRenderer(super.storage, AppDatabase db)
    : super(
        isVoiceReferenced: db.hasCommittedCharacterVoice,
        isVoiceCommitted: db.hasCommittedCharacterVoice,
        reserveVoiceActivation: db.reserveCharacterVoiceActivation,
        releaseVoiceActivation: db.releaseCharacterVoiceActivation,
        currentVoiceActivation: db.pendingCharacterVoiceOperation,
      );

  @override
  Future<bool> get isAvailable async => true;

  int rendered = 0;

  @override
  Future<Uint8List> auditionDraftVoice(String line, Uint8List embedding, ZonosAccent? accent, bool Function() owned) async {
    rendered++;
    expect(owned(), isTrue);
    expect(embedding, Uint8List(192 * 4));
    return Uint8List.fromList([11, 22]);
  }
}

class _ShutdownBarrier extends QueryInterceptor {
  _ShutdownBarrier(this.root, this.phase, {required this.member, required this.armed});

  final Directory root;
  final String phase;
  final bool member;
  bool armed;

  @override
  Future<void> runCustom(QueryExecutor executor, String statement, List<Object?> args) async {
    await super.runCustom(executor, statement, args);
    final table = member ? 'character_voice_receipts' : 'character_image_revision_receipts';
    if (armed && phase == 'before-commit' && statement.startsWith('INSERT INTO $table')) await _waitForKill(root);
  }

  @override
  Future<List<Map<String, Object?>>> runSelect(QueryExecutor executor, String statement, List<Object?> args) async {
    final rows = await super.runSelect(executor, statement, args);
    if (armed && !member && phase == 'after-commit' && statement.startsWith('SELECT 1 FROM character_image_revision_receipts')) await _waitForKill(root);
    return rows;
  }
}

Future<void> _waitForKill(Directory root) async {
  await File(p.join(root.path, 'shutdown-ready')).writeAsString('$pid', flush: true);
  await Completer<void>().future;
}

ZonosReference _reference() {
  const rate = 24000;
  final wave = zonosWavHeader(rate * 2, rate, dataSize: rate * 2);
  for (var at = 44; at < wave.lengthInBytes; at += 2) {
    wave.setInt16(at, at % 4 == 0 ? 500 : -500, Endian.little);
  }
  return readZonosReference(wave.buffer.asUint8List());
}
