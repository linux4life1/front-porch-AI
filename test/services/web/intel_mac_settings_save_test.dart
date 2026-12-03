// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf_router/shelf_router.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/auth/auth_service.dart';
import 'package:front_porch_ai/services/web/facade/facades.dart';
import 'package:front_porch_ai/services/web/routes/routes.dart';
import 'package:front_porch_ai/services/web/web_server_deps.dart';

const _form = [
  'backend',
  'remoteApiUrl',
  'remoteModelName',
  'contextSize',
  'reasoningEnabled',
  'reasoningEffort',
  'generation',
  'systemPrompt',
  'bannedPhrases',
  'spellCheckLanguage',
  'workerBackend',
  'workerRemoteApiUrl',
  'workerRemoteModelName',
  'workerKoboldModelPath',
  'workerKoboldKcppsPath',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late AppDatabase db;
  late StorageService storage;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fpai intel mac save');
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      return call.method == 'getApplicationDocumentsDirectory' ? root.path : null;
    });
    SharedPreferences.setMockInitialValues({'update_auto_check': false});
    FlutterSecureStorage.setMockInitialValues({});
    storage = StorageService();
    await storage.initialized;
    await storage.backendSettings.setBackendType('openRouter');
    db = AppDatabase.forTesting();
  });

  tearDown(() async {
    await db.close();
    await root.delete(recursive: true);
  });

  Future<Router> api({bool mac = true, required String arch}) async {
    final engine = BackendManager(storage, onMac: mac, readArch: () async => arch);
    await engine.architectureKnown;
    final kobold = KoboldService(storage);
    final llm = LLMProvider(kobold, OpenRouterService(apiUrl: '', apiKey: '', modelName: ''), storage, engine);
    addTearDown(() {
      llm.dispose();
      kobold.dispose();
      engine.dispose();
    });
    final router = Router();
    WebSettingsRoutes(
      WebServerDeps(storage: storage, db: db, auth: AuthService(db), settingsFacade: SettingsFacade(storage, llm)),
      router,
    );
    return router;
  }

  Future<shelf.Response> save(Router api, Map<String, dynamic> Function(Map<String, dynamic> read) changes) async {
    final got = await api.call(shelf.Request('GET', Uri.parse('http://localhost/api/settings')));
    expect(got.statusCode, 200);
    final read = jsonDecode(await got.readAsString()) as Map<String, dynamic>;
    return api.call(
      shelf.Request(
        'POST',
        Uri.parse('http://localhost/api/settings'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({for (final key in _form) key: read[key], ...changes(read)}),
      ),
    );
  }

  Map<String, dynamic> warmer(Map<String, dynamic> read) => {
    ...(read['generation'] as Map<String, dynamic>),
    'temperature': storage.generationSettings.temperature + 0.25,
  };

  Future<Object?> error(shelf.Response res) async => (jsonDecode(await res.readAsString()) as Map)['error'];

  test('on an Intel Mac a switch to KoboldCpp is refused in the desktop\'s '
      'words, and nothing in that save is stored', () async {
    final before = storage.generationSettings.temperature;
    final res = await save(
      await api(arch: 'x86_64'),
      (read) => {'backend': 'kobold', 'remoteModelName': '', 'generation': warmer(read)},
    );

    expect(res.statusCode, 400);
    expect(await error(res), kIntelMacLocalUnsupported);
    expect(storage.backendSettings.backendType, 'openRouter');
    expect(storage.generationSettings.temperature, before);
  });

  test('so is a switch of the Realism evals host to KoboldCpp', () async {
    final res = await save(await api(arch: 'x86_64'), (read) => {'workerBackend': 'kobold'});

    expect(res.statusCode, 400);
    expect(await error(res), kIntelMacLocalUnsupported);
    expect(storage.workerBackendType, '');
  });

  test('KoboldCpp the Intel Mac already has, coming back with the form, is '
      'not a switch: the rest of the save is stored', () async {
    await storage.backendSettings.setBackendType('kobold');
    final before = storage.generationSettings.temperature;
    final res = await save(await api(arch: 'x86_64'), (read) => {'generation': warmer(read)});

    expect(res.statusCode, 200);
    expect(storage.backendSettings.backendType, 'kobold');
    expect(storage.generationSettings.temperature, closeTo(before + 0.25, 1e-9));
  });

  test('the same for a Realism evals host already on KoboldCpp', () async {
    await storage.setWorkerBackendType('kobold');
    final before = storage.generationSettings.temperature;
    final res = await save(await api(arch: 'x86_64'), (read) => {'generation': warmer(read)});

    expect(res.statusCode, 200);
    expect(storage.workerBackendType, 'kobold');
    expect(storage.generationSettings.temperature, closeTo(before + 0.25, 1e-9));
  });

  for (final (machine, mac, arch) in [('Apple Silicon', true, 'arm64'), ('a Windows or Linux PC', false, 'x86_64')]) {
    test('on $machine a switch to KoboldCpp goes through as before', () async {
      final res = await save(await api(mac: mac, arch: arch), (read) => {'backend': 'kobold', 'remoteModelName': ''});

      expect(res.statusCode, 200);
      expect(storage.backendSettings.backendType, 'kobold');
    });

    test('on $machine so does the Realism evals host', () async {
      final res = await save(await api(mac: mac, arch: arch), (read) => {'workerBackend': 'kobold'});

      expect(res.statusCode, 200);
      expect(storage.workerBackendType, 'kobold');
    });
  }
}
