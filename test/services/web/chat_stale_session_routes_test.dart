// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf_router/shelf_router.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/web/facade/chat_facade.dart';
import 'package:front_porch_ai/services/web/routes/chat_routes.dart';

import '../../helpers/reprocess_needs_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupReprocessPathProviderMock();

  Future<
    ({
      ReprocessHarness h,
      String aliceSession,
      String bobSession,
      Future<shelf.Response> Function(String path, Map<String, dynamic> body) post,
    })
  >
  bootRoutes() async {
    final h = ReprocessHarness();
    addTearDown(h.dispose);
    await h.boot();

    final alice = CharacterCard(name: 'Alice', firstMessage: 'Hello from Alice.');
    final bob = CharacterCard(name: 'Bob', firstMessage: 'Hello from Bob.');
    await h.repo.addCharacter(alice);
    await h.repo.addCharacter(bob);

    final facade = ChatFacade(h.chat, h.repo, null, null, null);
    final router = Router();
    WebChatRoutes(facade, router);

    Future<shelf.Response> post(String path, Map<String, dynamic> body) =>
        router.call(shelf.Request('POST', Uri.parse('http://localhost$path'), body: jsonEncode(body), headers: {'content-type': 'application/json'}));

    await h.chat.setActiveCharacter(alice);
    final aliceSession = h.chat.currentSessionId!;
    await h.chat.setActiveCharacter(bob);
    final bobSession = h.chat.currentSessionId!;
    return (h: h, aliceSession: aliceSession, bobSession: bobSession, post: post);
  }

  test('stale or empty sessionId is rejected with 409 stale_session without mutating the active chat', () async {
    final env = await bootRoutes();
    expect(env.bobSession, isNot(env.aliceSession));
    expect(env.h.chat.messages.length, 1);
    expect(env.h.chat.messages.single.text, 'Hello from Bob.');

    for (final req in [
      ('/api/chat/delete', {'index': 0, 'sessionId': env.aliceSession}),
      ('/api/chat/edit', {'index': 0, 'text': 'Corrupted', 'sessionId': env.aliceSession}),
      ('/api/chat/fork', {'index': 0, 'sessionId': env.aliceSession}),
      ('/api/chat/swipe', {'messageIndex': 0, 'direction': 1, 'sessionId': env.aliceSession}),
      ('/api/chat/send', {'text': 'Wrong chat', 'sessionId': env.aliceSession}),
      ('/api/chat/regenerate', {'sessionId': env.aliceSession}),
      ('/api/chat/continue', {'sessionId': env.aliceSession}),
      ('/api/chat/author-note', {'authorNote': 'Wrong note', 'strength': 5, 'sessionId': env.aliceSession}),
      ('/api/chat/theme-overrides', {'sessionId': env.aliceSession}),
      ('/api/chat/reprocess-needs', {'index': 0, 'critique': 'redo', 'sessionId': env.aliceSession}),
      ('/api/chat/reprocess-feelings', {'index': 0, 'sessionId': env.aliceSession}),
      ('/api/chat/revert-needs-reprocess', {'index': 0, 'sessionId': env.aliceSession}),
      ('/api/chat/delete', {'index': 0, 'sessionId': ''}),
    ]) {
      final res = await env.post(req.$1, req.$2);
      expect(res.statusCode, 409, reason: '${req.$1} should reject stale sessionId');
      final payload = jsonDecode(await res.readAsString()) as Map<String, dynamic>;
      expect(payload['code'], 'stale_session', reason: '${req.$1} should tag stale_session code');
    }

    expect(env.h.chat.currentSessionId, env.bobSession);
    expect(env.h.chat.messages.length, 1);
    expect(env.h.chat.messages.single.text, 'Hello from Bob.');
    expect(env.h.chat.authorNote, isEmpty);
  });

  test('omitted or matching sessionId succeeds, invalidates prior session after fork, and keeps domain 409s untagged', () async {
    final env = await bootRoutes();

    // Omitting sessionId remains backward-compatible for callers without a captured session.
    final editWithoutSession = await env.post('/api/chat/edit', {'index': 0, 'text': 'Legacy edit.'});
    expect(editWithoutSession.statusCode, 200);
    expect(env.h.chat.messages.single.text, 'Legacy edit.');

    // Matching sessionId succeeds on edit, fork, and delete.
    final editOk = await env.post('/api/chat/edit', {'index': 0, 'text': 'Updated Bob.', 'sessionId': env.bobSession});
    expect(editOk.statusCode, 200);
    expect(env.h.chat.messages.single.text, 'Updated Bob.');

    // A non-stale domain 409 (e.g. out-of-range fork index) must not carry code: stale_session.
    final domainConflict = await env.post('/api/chat/fork', {'index': 99, 'sessionId': env.bobSession});
    expect(domainConflict.statusCode, 409);
    final domainPayload = jsonDecode(await domainConflict.readAsString()) as Map<String, dynamic>;
    expect(domainPayload['code'], isNull);

    final forkOk = await env.post('/api/chat/fork', {'index': 0, 'sessionId': env.bobSession});
    expect(forkOk.statusCode, 200);
    final forkedSession = env.h.chat.currentSessionId!;
    expect(forkedSession, isNot(env.bobSession));

    // Old bobSession is now stale after fork.
    final deleteAfterFork = await env.post('/api/chat/delete', {'index': 0, 'sessionId': env.bobSession});
    expect(deleteAfterFork.statusCode, 409);
    expect((jsonDecode(await deleteAfterFork.readAsString()) as Map<String, dynamic>)['code'], 'stale_session');
    expect(env.h.chat.messages.length, 1);

    // Current forkedSession succeeds.
    final deleteOk = await env.post('/api/chat/delete', {'index': 0, 'sessionId': forkedSession});
    expect(deleteOk.statusCode, 200);
    expect(env.h.chat.messages, isEmpty);
  });

  test('history deletion conflict returns 409 and retains the selected session', () async {
    final env = await bootRoutes();
    env.h.chat.beginSessionLoad();
    try {
      final res = await env.post('/api/chat/session', {
        'action': 'delete-many',
        'sessionIds': [env.bobSession],
      });
      expect(res.statusCode, 409);
      final payload = jsonDecode(await res.readAsString()) as Map<String, dynamic>;
      expect(payload['error'], contains('Wait for the chat to finish opening'));
      expect(env.h.chat.currentSessionId, env.bobSession);
      expect(await env.h.db.getSessionById(env.bobSession), isNotNull);
    } finally {
      env.h.chat.endSessionLoad();
    }
    final retry = await env.post('/api/chat/session', {
      'action': 'delete-many',
      'sessionIds': [env.bobSession],
      'startReplacement': false,
    });
    expect(retry.statusCode, 200);
    expect(await env.h.db.getSessionById(env.bobSession), isNull);
  });

}
