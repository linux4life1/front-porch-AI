// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf_router/shelf_router.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/auth/auth_service.dart';
import 'package:front_porch_ai/services/web/facade/backend_facade.dart';
import 'package:front_porch_ai/services/web/routes/backend_routes.dart';
import 'package:front_porch_ai/services/web/web_server_deps.dart';

import '../../golden/support/fakes_services.dart';

class _Engine extends BackendManager {
  _Engine(super.storage, {required this.intelMac});
  final bool intelMac;

  @override
  bool get isIntelMac => intelMac;
}

void main() {
  late Directory root;
  late AppDatabase db;
  late StorageService storage;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    root = Directory.systemTemp.createTempSync('fpai intel mac phone');
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      return call.method == 'getApplicationDocumentsDirectory' ? root.path : null;
    });
    SharedPreferences.setMockInitialValues({});
    storage = StorageService();
    await storage.initialized;
    await storage.backendSettings.setBackendType('kobold');
    db = AppDatabase.forTesting();
  });

  tearDown(() async {
    await db.close();
    root.deleteSync(recursive: true);
  });

  Future<Map<String, dynamic>> statusOn({required bool intelMac}) async {
    final kobold = KoboldService(storage);
    final provider = LLMProvider(
      kobold,
      OpenRouterService(apiUrl: '', apiKey: '', modelName: ''),
      storage,
      _Engine(storage, intelMac: intelMac),
    );
    addTearDown(() {
      provider.dispose();
      kobold.dispose();
    });
    final router = Router();
    WebBackendRoutes(
      WebServerDeps(storage: storage, db: db, auth: AuthService(db)),
      router,
      backend: BackendFacade(provider, storage, FakeModelManager()),
    );
    final res = await router.call(shelf.Request('GET', Uri.parse('http://localhost/api/backend/status')));
    expect(res.statusCode, 200);
    return jsonDecode(await res.readAsString()) as Map<String, dynamic>;
  }

  test('on an Intel Mac the phone is told local models cannot run', () async {
    final status = await statusOn(intelMac: true);

    expect(status['localUnsupported'], isTrue);
    expect(status['isLocal'], isTrue, reason: 'the backend is still KoboldCpp');
  });

  test('elsewhere it is false, and the rest of the status is as it was', () async {
    final status = await statusOn(intelMac: false);

    expect(status['localUnsupported'], isFalse);
    expect(status['isLocal'], isTrue);
    expect(status['phase'], 'stopped');
  });

  test('the phone says the desktop\'s own sentence', () {
    final phone = File('web_ui/src/backendOptions.ts').readAsStringSync();

    expect(phone, contains("'$kIntelMacLocalUnsupported'"));
  });
}
