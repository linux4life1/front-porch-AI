// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/model_identity.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chat/generation_metadata.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/gguf_vocab_file.dart';

void _setupPathProviderMock() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'getApplicationDocumentsDirectory') {
          return Directory.systemTemp.createTempSync('fpai_genmeta_').path;
        }
        return null;
      });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _setupPathProviderMock();

  late Directory dir;
  late StorageService storage;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'update_auto_check': false});
    dir = await Directory.systemTemp.createTemp('fpai_genmeta_model_');
    storage = StorageService();
    await storage.initialized;
    clearModelFingerprintCache();
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test(
    'schema version stays 80: generation metadata lives in swipe JSON',
    () async {
      final db = AppDatabase.forTesting();
      expect(db.schemaVersion, 80);
      expect(
        db.allTables.map((t) => t.actualTableName),
        isNot(contains('generation_metadata')),
      );
      await db.close();
    },
  );

  test('local capture records filename, quant, fingerprint, KV, SWA, context, and sampling', () async {
    final model = p.join(dir.path, 'hero-Q5_K_M.gguf');
    await File(model)
        .writeAsBytes(ggufWithVocab(tokens: const ['x'], template: 't'));
    await storage.backendSettings.setBackendType('kobold');
    await storage.backendSettings.setLastUsedModelPath(model);

    final meta = await captureGenerationMetadata(storage: storage);
    expect(meta['backend'], 'KoboldCpp');
    expect(meta['model_filename'], 'hero-Q5_K_M.gguf');
    expect(meta['quantization'], 'Q5_K_M');
    expect(meta['header_fingerprint'], isA<String>());
    expect(meta.containsKey('sha256'), isFalse);
    expect(meta['kv_cache'], isNotNull);
    expect(meta.containsKey('swa'), isFalse);
    expect(meta['context_size'], isA<int>());
    expect(meta['sampling'], isA<Map>());
    expect((meta['sampling'] as Map).containsKey('temperature'), isTrue);
  });

  test(
    'Hugging Face sidecar is labeled SHA256, not Header Fingerprint',
    () async {
      final model = p.join(dir.path, 'hero-Q6_K.gguf');
      await File(model)
          .writeAsBytes(ggufWithVocab(tokens: const ['x'], template: 't'));
      const sha =
          'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd';
      await saveHuggingFaceSha256(model, sha);
      await storage.backendSettings.setBackendType('kobold');
      await storage.backendSettings.setLastUsedModelPath(model);

      final meta = await captureGenerationMetadata(storage: storage);
      expect(meta['sha256'], sha);
      expect(meta.containsKey('header_fingerprint'), isFalse);
    },
  );

  test(
    'kcpps launch flags record SWA and KV when the preset is on disk',
    () async {
      final model = p.join(dir.path, 'hero-i1-Q6_K.gguf');
      await File(model)
          .writeAsBytes(ggufWithVocab(tokens: const ['x'], template: 't'));
      final kcpps = p.join(dir.path, 'preset.kcpps');
      await File(
        kcpps,
      ).writeAsString('{"quantkv":"q8_0","useswa":true,"nofastforward":true}');
      await storage.backendSettings.setBackendType('kobold');
      await storage.backendSettings.setLastUsedModelPath(model);
      await storage.backendSettings.setActiveKcppsPath(kcpps);

      final meta = await captureGenerationMetadata(storage: storage);
      expect(meta['quantization'], 'i1-Q6_K');
      expect(meta['kv_cache'], 'q8_0');
      expect(meta['swa'], isTrue);
    },
  );

  test(
    'filename quant keeps Q5_K_M and i1-Q6_K instead of a coarse bucket',
    () {
      expect(quantFromFilenameExact('hero-Q5_K_M.gguf'), 'Q5_K_M');
      expect(quantFromFilenameExact('model.i1-Q6_K.gguf'), 'i1-Q6_K');
      expect(quantFromFilenameExact('plain-model.gguf'), isNull);
    },
  );

  test('remote capture omits local Kobold flags, hash, and version', () async {
    await storage.backendSettings.setBackendType('openRouter');
    await storage.backendSettings.setRemoteModelName('openrouter/some-model');

    final meta = await captureGenerationMetadata(storage: storage);
    expect(meta['backend'], 'OpenRouter');
    expect(meta['model_name'], 'openrouter/some-model');
    expect(meta.containsKey('sha256'), isFalse);
    expect(meta.containsKey('header_fingerprint'), isFalse);
    expect(meta.containsKey('kv_cache'), isFalse);
    expect(meta.containsKey('swa'), isFalse);
    expect(meta.containsKey('backend_version'), isFalse);
    expect(meta['context_size'], isA<int>());
  });

  test(
    'stampGenerationMetadata mutates the existing metadata map in place',
    () async {
      await storage.backendSettings.setBackendType('openRouter');
      await storage.backendSettings.setRemoteModelName('scripted/remote-model');
      final slot = <String, dynamic>{'story_clock_before': 'kept'};
      final reply = ChatMessage(
        text: 'Hi',
        sender: 'Misty',
        isUser: false,
        metadata: slot,
      );
      expect(identical(reply.metadata, reply.activeMetadata), isTrue);
      expect(identical(reply.metadata, reply.swipeMetadata.first), isTrue);

      await stampGenerationMetadata(reply, storage: storage);

      expect(identical(reply.metadata, reply.swipeMetadata.first), isTrue);
      expect(identical(reply.metadata, reply.activeMetadata), isTrue);
      expect(reply.metadata?['story_clock_before'], 'kept');
      expect(reply.metadata?[kGenerationMeta], isA<Map>());
      expect(generationMetaOf(reply)?['model_name'], 'scripted/remote-model');
    },
  );

  test('wrong-typed generation fields do not throw in identity key', () {
    expect(
      () => generationIdentityKey({
        'model_name': 12,
        'model_filename': true,
        'backend': ['KoboldCpp'],
        'sha256': 99,
      }),
      returnsNormally,
    );
    expect(
      generationIdentityKey({
        'model_name': 12,
        'model_filename': true,
        'backend': ['KoboldCpp'],
      }),
      isNull,
    );
  });
}
