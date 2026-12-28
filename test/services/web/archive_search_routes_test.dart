// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/web/auth/auth_service.dart';
import 'package:front_porch_ai/services/web/middleware/auth_middleware.dart';
import 'package:front_porch_ai/services/web/routes/archive_search_routes.dart';
import 'package:front_porch_ai/services/web/web_server_deps.dart';

import '../../golden/support/fakes_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('archive API returns scoped saved snippets, no-store and exact message index', () async {
    final db = AppDatabase.forTesting(sameIsolate: true);
    addTearDown(db.close);
    await db.into(db.characters).insert(CharactersCompanion.insert(id: 'c1', name: 'Archive Character'));
    await db.into(db.sessions).insert(SessionsCompanion.insert(id: 'session', characterId: const Value('c1')));
    await db
        .into(db.messages)
        .insert(
          MessagesCompanion.insert(
            id: 'msg',
            sessionId: 'session',
            position: 0,
            sender: 'Speaker',
            isUser: false,
            swipes: Value(jsonEncode(['Only a saved parchment'])),
          ),
        );
    final router = Router();
    WebArchiveSearchRoutes(router, database: () async => db);

    Future<Response> request(String path, [Map<String, Object>? body]) => router.call(
      Request(
        body == null ? 'GET' : 'POST',
        Uri.parse('http://localhost$path'),
        body: body == null ? null : jsonEncode(body),
        headers: {'content-type': 'application/json'},
      ),
    );

    final owners = await request('/api/chat/archive-search/owners');
    expect(owners.statusCode, 200);
    expect(
      (jsonDecode(await owners.readAsString()) as Map)['owners'],
      equals([
        {'id': 'c1', 'name': 'Archive Character', 'kind': 'character'},
      ]),
    );
    final found = await request('/api/chat/archive-search', {'query': 'saved parchment', 'ownerKind': 'character', 'ownerId': 'c1'});
    expect(found.statusCode, 200);
    expect(found.headers['cache-control'], 'no-store');
    final results = (jsonDecode(await found.readAsString()) as Map)['hits'] as List;
    expect(results.single['messageId'], 'msg');
    expect(results.single['snippet'], 'Only a saved parchment');
    final limited = await request('/api/chat/archive-search', {'query': 'saved parchment', 'limit': 1});
    final limitedBody = jsonDecode(await limited.readAsString()) as Map;
    expect(limitedBody['hits'], hasLength(1));
    expect(limitedBody['scanned'], 1);
    expect(limitedBody['nextCursor'], isNotNull);
    expect((await request('/api/chat/archive-search', {'query': 'saved parchment', 'limit': 41})).statusCode, 400);
    final index = await request('/api/chat/archive-search/index', {'sessionId': 'session', 'messageId': 'msg'});
    expect(jsonDecode(await index.readAsString()), {'index': 0});
    final missing = await request('/api/chat/archive-search/index', {'sessionId': 'not-session', 'messageId': 'msg'});
    expect(missing.statusCode, 404);
    final invalid = await request('/api/chat/archive-search', {'query': '', 'before': -1});
    expect(invalid.statusCode, 400);
  });

  test('archive endpoints require the same live local account token as other chat routes', () async {
    final db = AppDatabase.forTesting(sameIsolate: true);
    addTearDown(db.close);
    final storage = FakeStorageService();
    addTearDown(storage.dispose);
    final auth = AuthService(db);
    expect(await auth.setupAccount('owner', 'fixture-password', isDirectLoopbackClient: true), SetupStatus.success);
    final login = await auth.login('owner', 'fixture-password');
    expect(login.status, LoginStatus.success);
    final token = login.token!;
    final router = Router();
    var reads = 0;
    WebArchiveSearchRoutes(
      router,
      database: () async {
        reads++;
        return db;
      },
    );
    final handler = Pipeline()
        .addMiddleware(WebAuthMiddleware(WebServerDeps(storage: storage, db: db, auth: auth)).middleware)
        .addHandler(router.call);

    Future<Response> request(String path, String? cookie, [Map<String, Object>? body]) async => handler(
      Request(
        body == null ? 'GET' : 'POST',
        Uri.parse('http://localhost$path'),
        body: body == null ? null : jsonEncode(body),
        headers: {'content-type': 'application/json', if (cookie != null) 'cookie': 'fpa_session=$cookie'},
      ),
    );
    final paths = <(String, Map<String, Object>?)>[
      ('/api/chat/archive-search/owners', null),
      ('/api/chat/archive-search', {'query': 'private phrase'}),
      ('/api/chat/archive-search/index', {'sessionId': 'private-session', 'messageId': 'private-message'}),
    ];
    for (final (path, body) in paths) {
      expect((await request(path, null, body)).statusCode, 401);
      expect((await request(path, 'not-a-session', body)).statusCode, 401);
    }
    expect(reads, 0);
    expect((await request(paths.first.$1, token)).statusCode, 200);
    expect(reads, 1);
    await auth.logout(token);
    for (final (path, body) in paths) {
      expect((await request(path, token, body)).statusCode, 401);
    }
    expect(reads, 1);
  });
}
