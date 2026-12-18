// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/zonos_accent.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/tts_voice_info.dart';
import 'package:front_porch_ai/services/tts/voice_creation/voice_creation.dart';
import 'package:front_porch_ai/services/tts/voice_creation/voice_creation_worker.dart';
import 'package:front_porch_ai/services/tts/voice_creation/voice_draft_pool.dart';
import 'package:front_porch_ai/services/tts/zonos_engine.dart';
import 'package:front_porch_ai/services/tts/zonos_model_pack.dart';
import 'package:front_porch_ai/services/tts/zonos_voice_catalog.dart';

ZonosReference _reference(int level) {
  final wav = zonosWavHeader(48000, 24000, dataSize: 48000);
  for (var i = 44; i < wav.lengthInBytes; i += 2) {
    wav.setInt16(i, i % 4 == 0 ? level : -level, Endian.little);
  }
  return readZonosReference(wav.buffer.asUint8List());
}

class _LoopbackHttp extends HttpOverrides {}

class _SupportedWorker extends VoiceCreationWorker {
  int memory = 12 << 30;
  @override
  Future<bool> supported() async => true;
  @override
  Future<({int memory, int disk})> capacity(Directory directory) async => (memory: memory, disk: 15 << 30);
}

class _SupportedRenderer extends ZonosEngine {
  _SupportedRenderer(super.storage);
  @override
  bool get supportsDraftPreview => true;
}

class _SlowRenderer extends ZonosEngine {
  _SlowRenderer(super.storage);
  final entered = Completer<void>();
  final released = Completer<void>();
  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<Uint8List> auditionDraftVoice(String line, Uint8List embedding, ZonosAccent? accent, bool Function() owned) async {
    if (!entered.isCompleted) entered.complete();
    await released.future;
    return Uint8List(1);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late StorageService storage;
  late AppDatabase db;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('fpai-voice-management-');
    storage = StorageService.sandbox(root.path);
    await storage.initialized;
    db = AppDatabase.forReunification(File('${root.path}/cards.sqlite'));
  });
  tearDown(() async {
    await db.close();
    storage.dispose();
    await root.delete(recursive: true);
  });

  test('repair recreates missing custom journals independently of normal migrations', () async {
    const tables = ['character_voice_receipts', 'character_image_revision_receipts', 'character_voice_activations', 'character_voice_create_intents'];
    for (final table in tables) {
      await db.customStatement('DROP TABLE $table');
    }
    final before = await db.customSelect("SELECT name FROM sqlite_master WHERE type = 'table'").get();
    expect(before.map((row) => row.read<String>('name')).toSet().intersection(tables.toSet()), isEmpty);
    await db.ensureSchemaIsRepaired();
    await db.ensureSchemaIsRepaired();
    for (final table in tables) {
      expect(await db.customSelect('SELECT * FROM $table').get(), isEmpty);
    }
  });

  test('only abandoned model stages are reclaimed and HTTPS cannot downgrade at a redirect', () async {
    final stage = await root.createTemp('.voice-model-download-');
    final installed = await root.createTemp('voice-design-');
    final unrelated = await root.createTemp('.voice-model-replaced-');
    await ZonosModelPack.reclaimDownloads(root);
    expect(await stage.exists(), isFalse);
    expect(await installed.exists(), isTrue);
    expect(await unrelated.exists(), isTrue);
    final source = Uri.parse('https://host.example/model');
    expect(ZonosModelPack.redirectTarget(source, '/next').scheme, 'https');
    expect(() => ZonosModelPack.redirectTarget(source, 'http://host.example/next'), throwsA(isA<HttpException>()));
  });

  test(
    'setup checks memory before writing and shutdown cancels an active designer transfer before cleanup',
    () => HttpOverrides.runWithHttpOverrides(() async {
      final started = Completer<void>();
      final verifying = Completer<void>();
      final worker = _SupportedWorker()..memory = 6 << 30;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        request.response
          ..contentLength = 8192
          ..bufferOutput = false
          ..add([1, 2]);
        await request.response.flush();
        started.complete();
      });
      late final VoiceCreation creator;
      creator = VoiceCreation(
        modelDirectory: () => storage.modelsDir,
        renderer: _SupportedRenderer(storage),
        worker: worker,
        liveSpeech: () => false,
        onChanged: () {
          if (!verifying.isCompleted && creator.modelStatus(VoiceDesigner.qwen)?.phase == ZonosModelPhase.verifying) verifying.complete();
        },
        modelPack: (provider, root, changed) => ZonosModelPack(
          root,
          packDirectory: provider.name,
          onChanged: changed,
          source: Uri(scheme: 'http', host: server.address.address, port: server.port, path: '/'),
          assets: {'test.gguf': (bytes: 8192, sha: 'unused', source: null)},
        ),
      );
      addTearDown(creator.shutdown);
      expect(await creator.setup(VoiceDesigner.qwen), isFalse);
      expect(creator.setupError, contains('7 GiB'));
      expect(creator.setupErrorProvider, VoiceDesigner.qwen);
      expect(started.isCompleted, isFalse);
      worker.memory = 12 << 30;
      final installing = creator.install(VoiceDesigner.moss);
      await started.future.timeout(const Duration(seconds: 5));
      final joined = creator.setup(VoiceDesigner.moss);
      expect(creator.setupProvider, VoiceDesigner.moss);
      expect(creator.setup(VoiceDesigner.qwen), same(joined));
      expect(creator.setupError, isNull);
      expect(creator.setupErrorProvider, isNull);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      creator.cancelSetup();
      expect(await joined.timeout(const Duration(seconds: 2)), isFalse);
      final queued = creator.setup(VoiceDesigner.qwen);
      await verifying.future.timeout(const Duration(seconds: 5));
      expect(creator.modelStatus(VoiceDesigner.qwen)?.phase, ZonosModelPhase.verifying);
      creator.cancelSetup();
      expect(await queued.timeout(const Duration(seconds: 2)), isFalse);
      expect(creator.modelStatus(VoiceDesigner.moss)?.phase, ZonosModelPhase.downloading);
      final stages = await storage.modelsDir.list().where((entry) => entry.path.contains('.voice-model-download-')).toList();
      expect(stages, hasLength(1));
      final cleanup = ZonosModelPack.reclaimDownloads(storage.modelsDir);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(await stages.single.exists(), isTrue);
      await VoiceCreation.stopAll();
      expect(await installing, isFalse);
      await cleanup;
      expect(await stages.single.exists(), isFalse);
      expect(creator.settingUp, isFalse);
      expect(creator.setupProvider, isNull);
    }, _LoopbackHttp()),
  );

  test('a failed capability probe can succeed on the next request', () async {
    final binary = File('${root.path}/probe');
    final worker = VoiceCreationWorker(executable: binary.path);
    expect(await worker.supported(), isFalse);
    await binary.writeAsString('#!/bin/sh\necho front-porch-voice-creator 2\n');
    expect((await Process.run('chmod', ['+x', binary.path])).exitCode, 0);
    expect(await worker.supported(), isTrue);
  }, skip: Platform.isWindows);

  test('stopping a slow renderer blocks overlapping work and releases it when settled', () async {
    final renderer = _SlowRenderer(storage);
    final pool = VoiceDraftPool();
    final creator = VoiceCreation(modelDirectory: () => storage.modelsDir, renderer: renderer, liveSpeech: () => false, onChanged: () {}, drafts: pool);
    addTearDown(creator.shutdown);
    await creator.refresh();
    final draft = pool.open('desktop', 'a', create: true);
    draft.takes['one'] = VoiceTake(VoiceDesigner.qwen, _reference(500), 1)..embedding = Uint8List(768);
    final stopped = expectLater(creator.audition('desktop', 'a', 'one', null, preview: 'first'), throwsA(isA<VoiceGenerationInterrupted>()));
    await renderer.entered.future;
    final stopping = creator.cancel('desktop', 'a', 'first');
    await Future<void>.delayed(const Duration(milliseconds: 550));
    expect(creator.active, isTrue);
    final again = creator.audition('desktop', 'a', 'one', null, preview: 'second');
    expect(creator.operationStatus('desktop', 'a', 'second'), 'queued');
    final lateCancel = creator.cancel('desktop', 'a', 'first');
    renderer.released.complete();
    await Future.wait([stopped, stopping, lateCancel]);
    expect(await again, hasLength(1));
    expect(creator.active, isFalse);
  });

  test('64 distinct voices with the same name can be told apart and an unused slot can be recovered', () async {
    final renderer = ZonosEngine(storage);
    final creator = VoiceCreation(
      modelDirectory: () => storage.modelsDir,
      renderer: renderer,
      liveSpeech: () => false,
      onChanged: () {},
      saveDatabase: () => db,
    );
    addTearDown(creator.shutdown);
    final catalog = await renderer.voiceCatalog();
    Future<TtsVoiceInfo?> publish(int index) =>
        catalog.publishPrepared(name: 'Lantern', reference: _reference(500 + index), embedding: Uint8List(768), owned: () => true);
    for (var i = 0; i < ZonosVoiceCatalog.maxVoices; i++) {
      await publish(i);
    }
    final all = await creator.library();
    expect(all.map((voice) => voice.name).toSet(), hasLength(64));
    // A user can paste another entry's decorated display label as a real name.
    await creator.renameVoice(all[2].id, all.first.name);
    final renamed = await creator.library();
    expect(renamed.map((voice) => voice.name.toLowerCase()).toSet(), hasLength(64));
    expect(renamed.firstWhere((v) => v.id == all.first.id).rawName, 'Lantern');
    expect((await publish(0))?.id, isNotNull);
    await expectLater(publish(64), throwsFormatException);
    final id = all.first.id;
    await db.into(db.groups).insert(GroupsCompanion.insert(id: 'group', name: 'Harbor'));
    await db.into(db.groupMembers).insert(GroupMembersCompanion.insert(id: 'member', groupId: 'group', name: 'Keeper', ttsVoice: Value(id)));
    await expectLater(creator.deleteVoice(id), throwsStateError);
    await creator.renameVoice(id, 'Harbor');
    expect((await db.getGroupMembers('group')).single.ttsVoice, id);
    expect((await creator.library()).singleWhere((v) => v.id == id).usage, '1 private member');
    expect((await creator.library()).singleWhere((v) => v.id == id).locations, 'Keeper in Harbor');
    await creator.renameVoice(id, 'Alloy');
    await creator.renameVoice(all[3].id, 'Local · Alloy');
    final choices = characterVoiceChoices([
      const TtsVoiceInfo(id: 'alloy', name: ' Alloy ', gender: 'Neutral', language: 'English', engine: 'openai'),
      ...renderer.availableVoices.where((v) => v.id.startsWith('zonos-ref-')),
    ]);
    expect(choices.map((v) => v.name.trim().toLowerCase()).toSet(), hasLength(65));
    expect(choices.singleWhere((v) => v.id == id).originalName, 'Alloy');
    expect(choices.first.id, 'alloy');
    final selected = all.last.id;
    await creator.withAssignment(selected, '', () => expectLater(creator.deleteVoice(selected), throwsStateError));
    final second = all[4].id;
    await creator.withAssignments([selected, second, second], () async {
      await expectLater(creator.deleteVoice(second), throwsStateError);
      await expectLater(creator.deleteVoice(selected), throwsStateError);
    });
    await creator.deleteVoice(selected);
    await expectLater(creator.withAssignments([second, selected], () async => fail('do not start a partial group write')), throwsStateError);
    await expectLater(creator.withAssignment(selected, '', () async => fail('must not write the deleted ID')), throwsStateError);
    expect(await creator.withAssignment(selected, selected, () async => true), isTrue);
    expect((await publish(64))?.id, startsWith('zonos-ref-'));
    expect(await catalog.occupiedSlots, 64);
  });
}
