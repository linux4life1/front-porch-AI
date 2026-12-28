// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/web/routes/archive_search_routes.dart';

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
    final index = await request('/api/chat/archive-search/index', {'sessionId': 'session', 'messageId': 'msg'});
    expect(jsonDecode(await index.readAsString()), {'index': 0});
    final missing = await request('/api/chat/archive-search/index', {'sessionId': 'not-session', 'messageId': 'msg'});
    expect(missing.statusCode, 404);
    final invalid = await request('/api/chat/archive-search', {'query': '', 'before': -1});
    expect(invalid.statusCode, 400);
  });
}
