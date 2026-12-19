// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:front_porch_ai/ui/avatar_creation/avatar_creation_controller.dart';
import 'package:front_porch_ai/models/zonos_accent.dart';
import 'package:front_porch_ai/services/web/facade/character/character_card_edits.dart';
import 'package:flutter/material.dart'
    show Builder, MaterialApp, MediaQuery, MediaQueryData, Scaffold, Size, Text, TextButton, TextEditingController, TextScaler;
import 'package:provider/provider.dart';
import 'package:front_porch_ai/ui/character_creator/steps/review_step.dart';
import 'package:front_porch_ai/ui/dialogs/create_voice_button.dart' show CreateVoiceButton;

import '../../golden/support/fakes.dart' show FakeLLMProvider;

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/database/character_voice_receipts.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/web/routes/voice_creation_routes.dart' show checkExpectedCardFields;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/capability/image_reference_role.dart';
import 'package:front_porch_ai/services/character_store/character_editor_write.dart';
import 'package:front_porch_ai/ui/avatar_creation/avatar_creation_controller/avatar_creation_controller.dart';
import 'package:front_porch_ai/ui/character_creator/character_creator.dart';
import 'package:front_porch_ai/ui/dialogs/desktop_voice_selection.dart';
import 'package:front_porch_ai/ui/pages/create_character_page/create_character_draft.dart';
import 'package:front_porch_ai/ui/pages/create_character_page/create_character_saver.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

class _UnusedTts extends Fake implements TtsService {}

class _FixturePortraitGenerator extends Fake implements ImageGenService {
  _FixturePortraitGenerator(this.bytes);

  @override
  bool get isConfigured => false;
  final Uint8List bytes;

  @override
  Future<Uint8List?> generateImage({
    required String prompt,
    String? negativePrompt,
    String? size,
    Uint8List? referenceImage,
    String? model,
    bool isPortrait = false,
    int? seed,
    double? denoise,
    StudioIntent intent = StudioIntent.create,
    double? editStrength,
  }) async => bytes;
}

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
  void discard() => discarded = true;
  bool discarded = false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory work;
  late StorageService storage;
  late AppDatabase db;
  late CharacterRepository repo;

  setUp(() async {
    work = await Directory.systemTemp.createTemp('voice-create-snapshot-');
    addTearDown(() => work.delete(recursive: true));
    SharedPreferences.setMockInitialValues({});
    const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(pathProvider, (_) async => work.path);
    storage = StorageService();
    addTearDown(storage.dispose);
    await storage.initialized;
    db = AppDatabase.forReunification(File('${work.path}/library.sqlite'));
    addTearDown(db.close);
    repo = CharacterRepository(db, storage);
    addTearDown(repo.dispose);
    await repo.whenLoaded;
  });

  testWidgets('compact AI Review keeps an unnamed card’s voice controls reachable at larger text', (tester) async {
    await tester.binding.setSurfaceSize(const Size(520, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final state = CreatorState()..adoptGeneratedProfile(CharacterCard(name: ''));
    addTearDown(state.dispose);
    final llm = FakeLLMProvider();
    addTearDown(llm.dispose);
    final imageService = ImageGenService(storage);
    addTearDown(imageService.dispose);
    final tts = TtsService(storage, VoiceManager(storage));
    addTearDown(tts.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider<LLMProvider>.value(value: llm),
            ChangeNotifierProvider<ImageGenService>.value(value: imageService),
            ChangeNotifierProvider<StorageService>.value(value: storage),
            ChangeNotifierProvider<CharacterRepository>.value(value: repo),
            ChangeNotifierProvider<TtsService>.value(value: tts),
          ],
          child: MediaQuery(
            data: const MediaQueryData(size: Size(520, 720), textScaler: TextScaler.linear(1.3)),
            child: Scaffold(
              body: ReviewStep(state: state, onVoiceSelected: (_) {}, onCreatedVoice: (_) {}),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final action = find.text('Create voice');
    await tester.ensureVisible(action);
    await tester.pump();
    final button = tester.widget<CreateVoiceButton>(find.byType(CreateVoiceButton));
    expect(button.voiceFor, 'New character');
    expect(button.characterName, isEmpty);
    expect(action.hitTestable(), findsOneWidget);
    expect(tester.getTopLeft(find.text('Review')).dy, greaterThan(tester.getBottomLeft(action).dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('AI Review requires a deliberate choice before retrying a changed voice', (tester) async {
    bool? choice;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => choice = await showVoiceConflict(context, saved: 'Wyatt', choice: 'Harbor'),
              child: const Text('Review'),
            ),
          ),
        ),
      ),
    );
    for (final action in {'Cancel': null, 'Use saved voice': false, 'Reapply my choice': true}.entries) {
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Saved voice: Wyatt. Your choice: Harbor.'), findsOneWidget);
      await tester.tap(find.text(action.key));
      await tester.pumpAndSettle();
      expect(choice, action.value);
    }
  });

  test('Desktop Create persists the captured lorebook and falls back when the source portrait cannot be read', () async {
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

  test('AI Review only releases voice edits when another profile succeeds', () {
    final state = CreatorState();
    addTearDown(state.disposeControllers);
    final a = CharacterCard(name: 'Harbor Keeper');
    state.adoptGeneratedProfile(a);
    state.reviewBaseline = a;
    final pending = _PausedPublication();
    final voice = state.reviewVoice
      ..selected = 'wyatt'
      ..baseline = 'savannah'
      ..pending = pending
      ..pendingBaseline = 'savannah'
      ..accent = (value: (kind: ZonosAccentKind.irish, strength: 1.5), baseline: null);
    state.currentStep = 2;
    state.profile.reset();
    state.review.reset();
    state.currentStep = 7;
    expect(voice.selected, 'wyatt');
    expect(voice.pending, same(pending));
    expect(voice.accent?.value?.kind, ZonosAccentKind.irish);
    expect(pending.discarded, isFalse);

    final b = CharacterCard(name: 'Lighthouse keeper');
    state.adoptGeneratedProfile(b);
    expect(state.generatedCard, same(b));
    expect(pending.discarded, isTrue);
    expect([voice.pending, voice.pendingBaseline, voice.selected, voice.baseline, voice.accent, state.reviewBaseline], everyElement(isNull));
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

  test('AI Review follows the existing portrait card ID and applies lore selection once', () async {
    final state = CreatorState();
    addTearDown(state.disposeControllers);
    state.generatedCard = CharacterCard(
      name: 'Harbor Keeper',
      lorebook: Lorebook(
        entries: [
          for (final key in ['first', 'skipped', 'last']) LorebookEntry(key: key, content: key),
        ],
      ),
    );
    state.lorebookEntryEnabled[1] = false;
    final portraitStarted = Completer<void>();
    final finishAttempted = Completer<void>();
    final resumed = Completer<void>();
    final portrait = serializeCharacterEditorWrite(state, () async {
      final card = (await state.saveCharacterForPortrait(repo: repo, storage: storage))!;
      portraitStarted.complete();
      await resumed.future;
      final image = img.Image(width: 8, height: 8);
      img.fill(image, color: img.ColorRgb8(11, 73, 192));
      await repo.replacePortrait(card, img.encodePng(image));
      return card;
    });
    await portraitStarted.future;
    const voice = 'zonos-ref-00000000-0000-0000-0000-000000000001';
    final finish = serializeCharacterEditorWrite(state, () async {
      finishAttempted.complete();
      final prepared = state.prepareCharacterForSave(state.generatedCard!, detach: true);
      final id = prepared.dbId;
      expect(id, isNotNull);
      final assignment = CharacterVoiceSave(db, 'review-voice', voice, activationTarget: 'character:$id', expectedVoice: '', reusingCatalogVoice: true);
      expect(await assignment.run(() => state.saveCharacter(repo: repo, storage: storage, voiceOverride: voice, prepared: prepared)), isTrue);
      return prepared;
    });
    await Future<void>.delayed(Duration.zero);
    expect(finishAttempted.isCompleted, isFalse);
    resumed.complete();

    final withPortrait = await portrait;
    final withVoice = await finish;
    expect((await db.getAllCharacters()).single.id, withPortrait.dbId);
    expect((await db.characterVoiceReceipt('review-voice'))?.id, withVoice.dbId);
    final saved = await V2CardService().readCard(withVoice.imagePath!);
    expect(saved?.ttsVoice, voice);
    final filepath = (await repo.getActiveCharacterCardById(withVoice.dbId!))!.imagePath!;
    final pixels = img.decodePng(await File(filepath).readAsBytes())!;
    expect(pixels.getPixel(0, 0).b, 192);
    expect(saved?.lorebook?.entries.map((item) => item.content), ['first', 'last']);
    expect(state.generatedCard?.lorebook?.entries, hasLength(3));
  });

  test('A pending generated assignment fences a manual AI Review Save before any published PNG write', () async {
    final state = CreatorState();
    addTearDown(state.disposeControllers);
    state.generatedCard = CharacterCard(name: 'Harbor Keeper', ttsVoice: 'savannah');
    final card = (await state.saveCharacterForPortrait(repo: repo, storage: storage))!;
    final image = File(card.imagePath!);
    final previous = await image.readAsBytes();
    await db.reserveCharacterVoiceActivation('character:${card.dbId}', 'hosted-operation', DateTime.now().add(const Duration(minutes: 5)));

    expect(await state.saveCharacter(repo: repo, storage: storage, voiceOverride: 'other-voice'), isFalse);
    expect(await image.readAsBytes(), previous);
    expect((await repo.getActiveCharacterCardById(card.dbId!))?.ttsVoice, 'savannah');
  });

  test('AI Review preserves a newer voice unless the author changes it, then rejects a stale override', () async {
    final state = CreatorState();
    addTearDown(state.disposeControllers);
    state.generatedCard = CharacterCard(name: 'Harbor Keeper', ttsVoice: 'savannah');
    final anchored = (await state.saveCharacterForPortrait(repo: repo, storage: storage))!;
    final otherEditor = detachedCharacterForEditorSave(anchored)..ttsVoice = 'wyatt';
    await repo.updateCharacter(otherEditor);
    final image = File(anchored.imagePath!);
    final beforeRejectedSave = await image.readAsBytes();

    expect(await state.saveCharacter(repo: repo, storage: storage, voiceOverride: 'other-voice'), isFalse);
    expect(await image.readAsBytes(), beforeRejectedSave);

    await state.saveCharacterForPortrait(repo: repo, storage: storage);
    expect(state.generatedCard?.ttsVoice, 'wyatt');
    expect(await state.saveCharacter(repo: repo, storage: storage, voiceOverride: 'other-voice', voiceBaseline: 'savannah'), isFalse);
    expect(await V2CardService().readCard(image.path).then((card) => card?.ttsVoice), 'wyatt');

    state.descController.text = 'A voice-independent edit.';
    expect(await state.saveCharacter(repo: repo, storage: storage), isTrue);
    final saved = (await repo.getActiveCharacterCardById(anchored.dbId!))!;
    final png = (await V2CardService().readCard(saved.imagePath!))!;
    expect(saved.ttsVoice, 'wyatt');
    expect(png.ttsVoice, 'wyatt');
    expect(png.description, 'A voice-independent edit.');

    expect(await state.saveCharacter(repo: repo, storage: storage, voiceOverride: 'other-voice', voiceBaseline: saved.ttsVoice), isTrue);
    expect((await repo.getActiveCharacterCardById(anchored.dbId!))!.ttsVoice, 'other-voice');
    expect((await V2CardService().readCard(saved.imagePath!))!.ttsVoice, 'other-voice');
  });

  test('Edit rebases a voice decision on current fields and rejects overlapping text edits', () async {
    final state = CreatorState();
    addTearDown(state.disposeControllers);
    state.generatedCard = CharacterCard(name: 'Two editors', ttsVoice: 'savannah');
    final original = (await state.saveCharacterForPortrait(repo: repo, storage: storage))!;
    final remote = detachedCharacterForEditorSave(original)
      ..title = 'Remote title'
      ..ttsVoice = 'wyatt';
    await repo.updateCharacter(remote);
    final current = (await repo.getActiveCharacterCardById(original.dbId!))!;
    final local = detachedCharacterForEditorSave(original)
      ..description = 'My description'
      ..ttsVoice = 'scarlett';
    mergeConcurrentCardEdits(original, local, current);
    await repo.updateCharacter(local);
    final saved = (await V2CardService().readCard(local.imagePath!))!;
    expect(saved.title, 'Remote title');
    expect(saved.ttsVoice, 'scarlett');
    expect(saved.description, 'My description');
    final overlap = detachedCharacterForEditorSave(original)..title = 'Local title';
    expect(() => mergeConcurrentCardEdits(original, overlap, current), throwsStateError);
  });

  test('AI Review keeps remote edits through repeated portrait writes and a final voice save', () async {
    final state = CreatorState();
    addTearDown(state.disposeControllers);
    state.generatedCard = CharacterCard(name: 'Harbor', ttsVoice: 'savannah');
    state.descController.text = 'Original';
    final anchor = (await state.saveCharacterForPortrait(repo: repo, storage: storage))!;
    await repo.updateCharacter(detachedCharacterForEditorSave(anchor)..description = 'Remote');
    state.scenarioController.text = 'Local scene';
    final second = (await state.saveCharacterForPortrait(repo: repo, storage: storage))!;
    expect(second.description, 'Remote');
    expect(state.descController.text, 'Original');
    state.scenarioController.text = 'Revised scene';
    final finalCard = state.prepareCharacterForSave(state.generatedCard!, detach: true);
    expect(await state.saveCharacter(repo: repo, storage: storage, prepared: finalCard, voiceOverride: 'wyatt'), isTrue);
    final current = (await repo.getActiveCharacterCardById(anchor.dbId!))!;
    for (final card in [current, (await V2CardService().readCard(current.imagePath!))!]) {
      expect(card.description, 'Remote');
      expect(card.scenario, 'Revised scene');
      expect(card.ttsVoice, 'wyatt');
    }
  });

  test('Both editors reject reordering greetings underneath a positional seed and conflicting list replacements', () {
    final base = CharacterCard(name: 'Harbor', alternateGreetings: ['First', 'Second']);
    final remote = detachedCharacterForEditorSave(base)..alternateGreetings = ['Second', 'First'];
    final local = detachedCharacterForEditorSave(base)
      ..frontPorchExtensions = FrontPorchExtensions(greetingSeeds: [GreetingRealismSeed(characterEmotion: 'furious')]);
    expect(() => mergeConcurrentCardEdits(base, local, remote), throwsStateError);
    final selected = {
      'alternateGreetings': base.alternateGreetings,
      'greetingSeeds': [
        {'characterEmotion': 'furious'},
      ],
      'expectedFields': {'alternateGreetings': base.alternateGreetings, 'greetingSeeds': null},
    };
    expect(() => checkExpectedCardFields(selected, {'alternateGreetings': remote.alternateGreetings}), throwsStateError);
    checkExpectedCardFields(selected, {'alternateGreetings': base.alternateGreetings});
    final saved = {
      'tags': ['initial', 'remote'],
      'realism': {'trustLevel': 2.0},
    };
    expect(
      () => checkExpectedCardFields({
        'tags': ['local'],
        'expectedFields': {
          'tags': ['initial'],
        },
      }, saved),
      throwsStateError,
    );
    checkExpectedCardFields({
      'trustLevel': 3,
      'expectedFields': {'trustLevel': 2},
    }, saved);
    expect(
      () => checkExpectedCardFields({
        'trustLevel': 3,
        'expectedFields': {'trustLevel': 1},
      }, saved),
      throwsStateError,
    );
    expect(
      () => checkExpectedCardFields(
        {
          'lorebook': [],
          'expectedFields': {'lorebook': null},
        },
        {
          'lorebook': {
            'entries': [
              {'key': 'keeper'},
            ],
          },
        },
      ),
      throwsStateError,
    );
  });

  test('Hosted Edit checks the accent baseline before changing a card or a member', () {
    const saved = (kind: ZonosAccentKind.welsh, strength: 2.0);
    final card = CharacterCard(name: 'Harbor')..zonosAccent = saved;
    void clear(Object? expected) => applyCharacterFields(card, {'expectedAccent': expected, 'zonosAccent': null, 'name': 'Changed'}, needsSimDefault: false);
    expect(() => clear(null), throwsStateError);
    expect(() => clear({'id': 'invalid', 'strength': 0.5}), throwsFormatException);
    expect(card.name, 'Harbor');
    expect(card.zonosAccent, saved);
    clear(encodeZonosAccent(saved));
    expect(card.zonosAccent, isNull);
  });

  test('AI Review merges an untouched concurrent accent and rejects stale explicit steering', () async {
    final state = CreatorState();
    addTearDown(state.disposeControllers);
    state.generatedCard = CharacterCard(name: 'Accent keeper');
    final anchor = (await state.saveCharacterForPortrait(repo: repo, storage: storage))!;
    const remote = (kind: ZonosAccentKind.por, strength: 0.5);
    await repo.updateCharacter(
      detachedCharacterForEditorSave(anchor)
        ..zonosAccent = remote
        ..title = 'Remote title',
    );
    final local = state.prepareCharacterForSave(state.generatedCard!, detach: true);
    final stale = detachedCharacterForEditorSave(local)..zonosAccent = (kind: ZonosAccentKind.welsh, strength: 2.0);
    expect(await state.saveCharacter(repo: repo, storage: storage, prepared: stale, accentEdit: (baseline: null)), isFalse);
    expect(await state.saveCharacter(repo: repo, storage: storage, prepared: local), isTrue);
    expect((await repo.getActiveCharacterCardById(anchor.dbId!))!.zonosAccent, remote);
    expect((await repo.getActiveCharacterCardById(anchor.dbId!))!.title, 'Remote title');
    expect((await V2CardService().readCard(local.imagePath!))!.zonosAccent, remote);
    local.zonosAccent = null;
    expect(await state.saveCharacter(repo: repo, storage: storage, prepared: local, accentEdit: (baseline: remote)), isTrue);
    expect((await V2CardService().readCard(local.imagePath!))!.zonosAccent, isNull);
  });

  test('All raw ZONOS3 presets survive hosted edit, desktop reopen and PNG export, then clear', () async {
    final state = CreatorState();
    addTearDown(state.disposeControllers);
    state.generatedCard = CharacterCard(name: 'Accent checks');
    final card = (await state.saveCharacterForPortrait(repo: repo, storage: storage))!;
    const sets = {
      'accents_en': ['irish', 'australian', 'british', 'american', 'welsh', 'scottish', 'indian'],
      'accents_l1': ['hin', 'spa', 'fra', 'por', 'deu', 'vie', 'pol'],
    };
    expect(ZonosAccentKind.values, hasLength(14));
    for (final entry in sets.entries) {
      for (final id in entry.value) {
        for (final strength in zonosAccentStrengths) {
          applyCharacterFields(card, {
            'zonosAccent': {'id': id, 'strength': strength},
          }, needsSimDefault: false);
          expect(card.zonosAccent!.kind.nativeId, '${entry.key}.$id');
          expect(card.zonosAccent!.strength, strength);
        }
        await repo.updateCharacter(card);
        final saved = (await repo.getActiveCharacterCardById(card.dbId!))!;
        expect(saved.zonosAccent, card.zonosAccent);
        expect((await V2CardService().readCard(saved.imagePath!))!.zonosAccent, card.zonosAccent);
      }
    }
    applyCharacterFields(card, {'zonosAccent': null}, needsSimDefault: false);
    await repo.updateCharacter(card);
    expect((await repo.getActiveCharacterCardById(card.dbId!))!.zonosAccent, isNull);
    expect((await V2CardService().readCard(card.imagePath!))!.zonosAccent, isNull);
  });

  test('AI Review retries an entire expression ZIP after voice activation without partial rows', () async {
    final state = CreatorState();
    addTearDown(state.disposeControllers);
    state.generatedCard = CharacterCard(name: 'Expression checks');
    final card = (await state.saveCharacterForPortrait(repo: repo, storage: storage))!;
    final id = card.dbId!;
    final bytes = img.encodePng(img.Image(width: 8, height: 8));
    final controller = AvatarCreationController(
      initialPrompt: 'Harbor',
      storage: storage,
      repository: repo,
      card: card,
      ensureCardSaved: () async => card,
      imageGen: _FixturePortraitGenerator(bytes),
      resolveVisionFire: () async => null,
      peekVisionSupport: () async => null,
      serializePortraitWrite: (write) => serializeCharacterEditorWrite(state, write),
    );
    addTearDown(controller.dispose);
    final archive = Archive();
    for (final emotion in ['neutral', 'joy']) {
      archive.addFile(ArchiveFile('$emotion.png', bytes.length, bytes));
    }
    final zip = Uint8List.fromList(ZipEncoder().encode(archive));
    await db.reserveCharacterVoiceActivation('character:$id', 'hosted-operation', DateTime.now().add(const Duration(minutes: 5)));
    await expectLater(controller.importExpressionZip(zip), throwsA(isA<CharacterVoiceActivationConflict>()));
    expect(controller.extraUploads, isEmpty);
    expect(await repo.getAvatarImages(id), isEmpty);
    await db.releaseCharacterVoiceActivation('hosted-operation');
    expect(await controller.importExpressionZip(zip), (2, 0));
    expect(controller.extraUploads, hasLength(2));
    expect(await repo.getAvatarImages(id), hasLength(2));
  });

  test('A generated portrait reports a held activation conflict and can retry after release', () async {
    final state = CreatorState();
    addTearDown(state.disposeControllers);
    state.generatedCard = CharacterCard(name: 'Harbor Keeper');
    final card = (await state.saveCharacterForPortrait(repo: repo, storage: storage))!;
    final id = card.dbId!;
    final file = File(card.imagePath!);
    final previous = await file.readAsBytes();
    final pixels = img.Image(width: 8, height: 8);
    img.fill(pixels, color: img.ColorRgb8(11, 73, 192));
    final prompt = TextEditingController(text: 'Harbor Keeper');
    addTearDown(prompt.dispose);
    final failures = <String>[];
    final runner = AvatarPackRunner(
      storage: storage,
      imageGen: _FixturePortraitGenerator(img.encodePng(pixels)),
      repository: repo,
      anchor: AvatarCardAnchor(ensureCardSaved: () async => card, repository: repo, isDisposed: () => false, notify: () {}, card: card),
      qcGate: AvatarQcGate(resolveVisionFire: () async => null, peekVisionSupport: () async => null, isDisposed: () => false, notify: () {}),
      promptController: prompt,
      promptRules: () => storage.expressionSettings.expressionPromptRules,
      emotions: () => [],
      applyPortrait: (bytes) async {
        await repo.replacePortrait(card, bytes);
        return true;
      },
      isDisposed: () => false,
      isCancelled: () => false,
      onCancelled: () {},
      setStage: (_) {},
      fail: failures.add,
      notify: () {},
    );
    await db.reserveCharacterVoiceActivation('character:$id', 'hosted-operation', DateTime.now().add(const Duration(minutes: 5)));
    expect(await runner.generatePortrait(), isFalse);
    expect(failures.single, CharacterVoiceActivationConflict().message);
    expect(await file.readAsBytes(), previous);

    await db.releaseCharacterVoiceActivation('hosted-operation');
    expect(await runner.generatePortrait(), isTrue);
    final opened = (await repo.getActiveCharacterCardById(id))!;
    final saved = img.decodePng(await File(opened.imagePath!).readAsBytes())!;
    expect(saved.getPixel(0, 0).b, 192);
    expect(failures, hasLength(1));
  });
}
