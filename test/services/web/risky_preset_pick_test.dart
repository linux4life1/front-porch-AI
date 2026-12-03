// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf_router/shelf_router.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/auth/auth_service.dart';
import 'package:front_porch_ai/services/web/facade/backend_facade.dart';
import 'package:front_porch_ai/services/web/routes/backend_routes.dart';
import 'package:front_porch_ai/services/web/web_server_deps.dart';

import '../../golden/support/fakes_services.dart';
import '../kobold/loopback_kobold.dart';

void main() {
  late Directory root;
  late KoboldRig rig;
  late AppDatabase db;
  late Router router;

  setUp(() async {
    root = Directory.systemTemp.createTempSync('fpai risky pick');
    rig = await KoboldRig.start(root);
    await rig.storage.backendSettings.setLastUsedModelPath(rig.gguf('m.gguf'));
    db = AppDatabase.forTesting();
    router = Router();
    WebBackendRoutes(
      WebServerDeps(storage: rig.storage, db: db, auth: AuthService(db)),
      router,
      backend: BackendFacade(rig.provider, rig.storage, FakeModelManager()),
    );
  });

  tearDown(() async {
    await rig.close();
    await db.close();
    root.deleteSync(recursive: true);
  });

  Future<shelf.Response> pick(String path) => router.call(
    shelf.Request(
      'POST',
      Uri.parse('http://localhost/api/backend/local-model/preset'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'path': path}),
    ),
  );

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 300));

  Future<void> until(bool Function() done) async {
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (!done()) {
      if (DateTime.now().isAfter(deadline)) fail('KoboldCpp never loaded it');
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  test('a risky preset is refused with its reason: it is not chat\'s preset '
      'and the engine is never asked to load it', () async {
    final risky = rig.preset('Risky.kcpps', {
      'contextsize': 8192,
      'mcpfile': 'https://example.com/servers.json',
      'remotetunnel': true,
    });

    final res = await pick(risky.path);
    await settle();

    expect(res.statusCode, 422);
    final error = jsonDecode(await res.readAsString())['error'] as String;
    expect(error, contains('mcpfile'));
    expect(error, contains('remotetunnel'));
    expect(error, contains('pick another preset'));
    expect(rig.storage.backendSettings.activeKcppsPath, isNull);
    expect(rig.engine.reloads, isEmpty);
    expect(rig.kobold.running, isTrue);
  });

  test('a good preset is still picked, and loaded into the running '
      'engine', () async {
    final good = rig.preset('Good.kcpps', {'contextsize': 8192, 'mcpfile': '', 'remotetunnel': false});

    final res = await pick(good.path);

    expect(res.statusCode, 200);
    expect(rig.storage.backendSettings.activeKcppsPath, good.path);
    await until(() => rig.engine.model == 'koboldcpp/m');
    expect(rig.engine.reloads, [kStagedChatConfig]);
  });
}
