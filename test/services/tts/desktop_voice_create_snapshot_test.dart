// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/database/character_voice_receipts.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/character_creator/character_creator.dart';
import 'package:front_porch_ai/ui/dialogs/desktop_voice_selection.dart';
import 'package:front_porch_ai/ui/pages/create_character_page/create_character_draft.dart';
import 'package:front_porch_ai/ui/pages/create_character_page/create_character_saver.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _UnusedTts extends Fake implements TtsService {}

class _PausedPublication extends DesktopVoiceSelection {
  _PausedPublication() : super(_UnusedTts(), (draft: 'draft', take: 'take', name: 'Harbor voice'));

  final reachedSave = Completer<String>();
  final publish = Completer<void>();

  @override
  Future<T> save<T>(
    Future<T> Function(String id) write, {
    required bool Function(T) saved,
    required FutureOr<T> Function(CharacterVoiceReceipt) replay,
    String? expectedVoice,
    String? target,
    String? createIntent,
  }) async {
    reachedSave.complete(createIntent);
    await publish.future;
    return write('zonos-ref-00000000-0000-0000-0000-000000000001');
  }

  @override
  void discard() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Desktop Create persists the captured lorebook and falls back when the source portrait cannot be read', () async {
    final work = await Directory.systemTemp.createTemp('voice-create-snapshot-');
    addTearDown(() => work.delete(recursive: true));
    SharedPreferences.setMockInitialValues({});
    const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(pathProvider, (_) async => work.path);
    final storage = StorageService();
    addTearDown(storage.dispose);
    await storage.initialized;
    final db = AppDatabase.forReunification(File('${work.path}/library.sqlite'));
    addTearDown(db.close);
    final repo = CharacterRepository(db, storage);
    addTearDown(repo.dispose);
    await repo.whenLoaded;

    final draft = CreateCharacterDraft();
    addTearDown(draft.dispose);
    // Opening an existing directory as a portrait fails as a file read.
    draft.portraitSourcePath = work.path;
    final lore = LorebookEntry(key: 'harbor', content: 'Keep the lantern lit.');
    draft.lorebookEntries.add(lore);
    final selection = _PausedPublication();
    draft.replacePendingVoice(selection);

    final save = CreateCharacterSaver(repo: repo, storage: storage).save(draft, 'Harbor Keeper');
    final fingerprint = await Future.any([selection.reachedSave.future, save.then((_) => throw StateError('Expected publication to pause'))]);
    expect(fingerprint, contains(lore.content));
    lore.enabled = false;
    lore.content = 'This edit arrived after Save.';
    selection.publish.complete();

    final card = await save;
    final stored = await V2CardService().readCard(card.imagePath!);
    expect(await db.getAllCharacters(), hasLength(1));
    expect(stored?.ttsVoice, startsWith('zonos-ref-'));
    expect(stored?.lorebook?.entries.single.enabled, isTrue);
    expect(stored?.lorebook?.entries.single.content, 'Keep the lantern lit.');
  });

  test('AI Review captures one card without modifying the generated draft', () {
    final state = CreatorState();
    addTearDown(state.disposeControllers);
    final entry = LorebookEntry(key: 'harbor', content: 'Keep the lantern lit.');
    final generated = CharacterCard(
      name: 'Harbor Keeper',
      lorebook: Lorebook(entries: [entry]),
    );
    state.descController.text = 'Description at Save';
    final prepared = state.prepareCharacterForSave(generated, detach: true);

    entry.enabled = false;
    state.descController.text = 'Later description';

    expect(generated.description, isEmpty);
    expect(prepared.description, 'Description at Save');
    expect(prepared.lorebook!.entries.single.enabled, isTrue);
  });
}
