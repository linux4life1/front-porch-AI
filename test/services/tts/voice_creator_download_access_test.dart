// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/tts/voice_creation/voice_creation.dart';
import 'package:front_porch_ai/services/tts/zonos_engine.dart';
import 'package:front_porch_ai/services/web/facade/voice_facade.dart';
import 'package:front_porch_ai/services/web/middleware/auth_middleware.dart';
import 'package:front_porch_ai/services/web/routes/voice_creation_routes.dart';
import 'package:front_porch_ai/services/web/routes/voice_routes.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

void main() {
  late StorageService storage;
  late _Creator creator;
  late _VoiceFacade facade;
  late Router router;

  setUp(() async {
    final root = await Directory.systemTemp.createTemp('fpai-creator-downloads-');
    storage = StorageService.sandbox(root.path);
    await storage.initialized;
    creator = _Creator(storage);
    facade = _VoiceFacade(creator);
    router = Router();
    WebVoiceRoutes(facade, router);
    WebVoiceCreationRoutes(creator, router);
    addTearDown(() async {
      creator.dispose();
      storage.dispose();
      await root.delete(recursive: true);
    });
  });

  Future<Response> post(String path, {String user = 'local', String? origin, String provider = 'zonos3'}) => router(
    Request(
      'POST',
      Uri.parse('http://localhost$path'),
      headers: {'content-type': 'application/json', 'host': 'localhost', 'origin': ?origin},
      context: {kAuthUserIdContextKey: user},
      body: jsonEncode({'provider': provider}),
    ),
  );

  test('The host owner uses both renderer entry points and guests cannot start the shared job', () async {
    expect((await post('/api/voice/zonos/import', user: 'guest')).statusCode, 403);
    expect((await post('/api/voice/zonos/import', origin: 'https://unrelated.example')).statusCode, 403);
    final legacy = await post('/api/voice/zonos/install', user: 'guest');
    final install = await post('/api/voice/creator/install', user: 'guest');
    final cancel = await post('/api/voice/creator/cancel-install', user: 'guest', provider: 'moss');
    expect([legacy.statusCode, install.statusCode, cancel.statusCode], [403, 403, 403]);
    expect([facade.legacyStarts, creator.rendererStarts, creator.providerCancels], [0, 0, 0]);
    expect((await post('/api/voice/zonos/install')).statusCode, 200);
    expect((await post('/api/voice/creator/install')).statusCode, 200);
    expect([facade.legacyStarts, creator.rendererStarts], [1, 1]);
  });

  test('Guests can check the picker without opening or changing a voice draft', () async {
    for (final action in ['library', 'generate', 'sample', 'dialogue', 'cancel', 'operation', 'discard']) {
      expect((await post('/api/voice/creator/$action', user: 'guest')).statusCode, 403, reason: action);
    }
    final check = await post('/api/voice/creator/check', user: 'guest');
    expect(jsonDecode(await check.readAsString())['owner'], isFalse);
    final pending = await post('/api/voice/creator/pending', user: 'guest');
    expect(pending.statusCode, 200);
    expect(jsonDecode(await pending.readAsString()), {'pending': null});
  });

  test('The host owner can cancel a creator download, and a cross-origin request cannot alter it', () async {
    final rejected = await post('/api/voice/creator/cancel-install', origin: 'https://unrelated.example', provider: 'qwen');
    expect(rejected.statusCode, 403);
    expect(creator.providerCancels, 0);
    final sameOrigin = await post('/api/voice/creator/cancel-install', origin: 'http://localhost', provider: 'qwen');
    expect(sameOrigin.statusCode, 200);
    expect(creator.providerCancels, 1);
  });

  test('A host without the creator retains its standalone ZONOS3 install route', () async {
    creator.supportsCreation = false;
    expect((await post('/api/voice/zonos/install', user: 'guest')).statusCode, 403);
    expect((await post('/api/voice/creator/generate', user: 'guest')).statusCode, 403);
    expect((await post('/api/voice/zonos/install')).statusCode, 200);
    expect((await post('/api/voice/creator/install')).statusCode, 503);
    expect([facade.legacyStarts, creator.rendererStarts], [1, 0]);
  });
}

class _Creator extends VoiceCreation {
  _Creator(StorageService storage) : super(modelDirectory: () => storage.modelsDir, renderer: ZonosEngine(storage), liveSpeech: () => false, onChanged: () {});

  int rendererStarts = 0;
  int providerCancels = 0;
  bool supportsCreation = true;

  @override
  Future<bool> checkSupport() async => supportsCreation;

  @override
  Future<bool> installRenderer() async {
    rendererStarts++;
    return true;
  }

  @override
  bool cancelInstall(VoiceDesigner provider) {
    providerCancels++;
    return true;
  }
}

class _VoiceFacade implements VoiceFacade {
  _VoiceFacade(this.voiceCreation);

  @override
  final VoiceCreation voiceCreation;
  int legacyStarts = 0;

  @override
  bool installZonos() {
    legacyStarts++;
    return true;
  }

  @override
  Map<String, dynamic> status() => {};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
