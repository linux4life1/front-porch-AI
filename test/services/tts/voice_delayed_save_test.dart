// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/database/character_voice_receipts.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/services/character_repository.dart';
import 'package:front_porch_ai/services/character_store/character_editor_write.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/tts/voice_creation/voice_creation.dart';
import 'package:front_porch_ai/services/tts/voice_creation/voice_draft_pool.dart';
import 'package:front_porch_ai/services/tts/zonos_engine.dart';
import 'package:front_porch_ai/services/tts/zonos_voice_catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('abandoned drafts still expire and an editor cannot extend another editor’s take', () {
    final pool = VoiceDraftPool();
    final draft = pool.open('desktop', 'mine', create: true);
    final touched = DateTime.now().subtract(const Duration(minutes: 20));
    draft.touched = touched;
    expect(() => pool.open('guest', 'mine'), throwsStateError);
    expect(draft.touched, touched);
    draft.touched = DateTime.now().subtract(const Duration(minutes: 31));
    expect(() => pool.open('desktop', 'mine'), throwsStateError);
    expect(pool['mine'], isNull);
  });

  for (final minutes in [29, 31]) {
    test('First character save after $minutes idle minutes', () async {
      final root = await Directory.systemTemp.createTemp('pr810-idle-');
      addTearDown(() => root.delete(recursive: true));
      final storage = StorageService.sandbox(root.path);
      await storage.initialized;
      addTearDown(storage.dispose);
      final db = AppDatabase.forReunification(File('${root.path}/test.sqlite'));
      addTearDown(db.close);
      final repo = CharacterRepository(db, storage);
      await repo.whenLoaded;
      addTearDown(repo.dispose);
      await repo.saveNewCharacter(CharacterCard(name: 'Lantern', imagePath: '${storage.charactersDir.path}/lantern.png', ttsVoice: 'savannah'), null);
      final id = repo.characters.single.dbId!;
      final legacy = File(repo.characters.single.imagePath!);
      final renderer = ZonosEngine(
        storage,
        isVoiceReferenced: db.hasCommittedCharacterVoice,
        isVoiceCommitted: db.hasCommittedCharacterVoice,
        reserveVoiceActivation: db.reserveCharacterVoiceActivation,
        releaseVoiceActivation: db.releaseCharacterVoiceActivation,
      );
      final pool = VoiceDraftPool();
      final service = VoiceCreation(
        modelDirectory: () => storage.modelsDir,
        renderer: renderer,
        liveSpeech: () => false,
        onChanged: () {},
        saveDatabase: () => db,
        drafts: pool,
      );
      addTearDown(service.dispose);
      await service.refresh();
      const choice = (draft: '00000000-0000-4000-8000-000000000003', take: '00000000-0000-4000-8000-000000000004', name: 'Lantern');
      final wav = zonosWavHeader(48000, 24000, dataSize: 48000);
      for (var i = 44; i < wav.lengthInBytes; i += 2) {
        wav.setInt16(i, i % 4 == 0 ? 500 : -500, Endian.little);
      }
      final draft = pool.open('desktop', choice.draft, create: true);
      draft.takes[choice.take] = VoiceTake(VoiceDesigner.qwen, readZonosReference(wav.buffer.asUint8List()), 42)..embedding = Uint8List(768);
      draft.touched = DateTime.now().subtract(Duration(minutes: minutes));
      int writes = 0;
      Future<bool> save() => service.save(
        'desktop',
        choice,
        (voice) async {
          writes++;
          await repo.updateCharacter(detachedCharacterForEditorSave(repo.characters.single)..ttsVoice = voice);
          return true;
        },
        saved: (ok) => ok,
        replay: (_) => true,
        expectedVoice: 'savannah',
        target: 'character:$id',
      );
      expect(await save(), isTrue);
      expect(await save(), isTrue);
      expect((await db.getCharacterById(id)).ttsVoice, startsWith('zonos-ref-'));
      expect(writes, 1);
      expect(pool[choice.draft], isNull);
      final voice = (await service.library()).single;
      expect(voice.usage, '1 character');
      expect(await service.savedSample(voice.id), wav.buffer.asUint8List());
      await service.renameVoice(voice.id, 'Station');
      expect((await service.library()).single.name, 'Station');
      expect((await db.getCharacterById(id)).ttsVoice, voice.id);
      await expectLater(service.deleteVoice(voice.id), throwsStateError);
      if (minutes == 31) await legacy.writeAsString('somebody else now owns this filename');
      await repo.deleteCharacter((await repo.getActiveCharacterCardById(id))!);
      expect(await legacy.exists(), minutes == 31);
      expect((await service.library()).single.usage, isEmpty);
      await storage.ttsSettings.setTtsEngine('zonos3');
      await storage.ttsSettings.setTtsVoiceModel(voice.id);
      await storage.ttsSettings.setTtsEngine('kokoro');
      await expectLater(service.deleteVoice(voice.id), throwsStateError);
      await storage.ttsSettings.setTtsEngine('zonos3');
      await storage.ttsSettings.setTtsVoiceModel('wyatt');
      await service.deleteVoice(voice.id);
      expect(await db.hasCommittedCharacterVoice(voice.id), isFalse);
      expect(await service.library(), isEmpty);
      expect(await service.missingVoice(voice.id), contains('Wyatt without the character accent'));
    });
  }
}
