// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf_router/shelf_router.dart';

import 'package:front_porch_ai/services/web/facade/chat_facade.dart';
import 'package:front_porch_ai/services/web/routes/chat_routes.dart';

import '../../helpers/reprocess_needs_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupReprocessPathProviderMock();

  test('chat write routes reject stale sessionId without mutating the active conversation', () async {
    final h = ReprocessHarness();
    addTearDown(h.dispose);
    await h.boot();

    final alice = CharacterCard(
      name: 'Alice',
      firstMessage: 'Hello from Alice.',
    );
    final bob = CharacterCard(name: 'Bob', firstMessage: 'Hello from Bob.');
    await h.repo.addCharacter(alice);
    await h.repo.addCharacter(bob);

    final facade = ChatFacade(h.chat, h.repo, null, null, null);
    final router = Router();
    WebChatRoutes(facade, router);

    Future<shelf.Response> post(String path, Map<String, dynamic> body) =>
        router.call(
          shelf.Request(
            'POST',
            Uri.parse('http://localhost$path'),
            body: jsonEncode(body),
            headers: {'content-type': 'application/json'},
          ),
        );

    await h.chat.setActiveCharacter(alice);
    final aliceSession = h.chat.currentSessionId!;
    await h.chat.setActiveCharacter(bob);
    final bobSession = h.chat.currentSessionId!;
    expect(bobSession, isNot(aliceSession));
    expect(h.chat.messages.length, 1);
    expect(h.chat.messages.single.text, 'Hello from Bob.');

    // Stale sessionId must be rejected on delete, edit, fork, swipe, send, author-note, and theme-overrides.
    for (final req in [
      ('/api/chat/delete', {'index': 0, 'sessionId': aliceSession}),
      (
        '/api/chat/edit',
        {'index': 0, 'text': 'Corrupted', 'sessionId': aliceSession},
      ),
      ('/api/chat/fork', {'index': 0, 'sessionId': aliceSession}),
      (
        '/api/chat/swipe',
        {'messageIndex': 0, 'direction': 1, 'sessionId': aliceSession},
      ),
      ('/api/chat/send', {'text': 'Wrong chat', 'sessionId': aliceSession}),
      ('/api/chat/regenerate', {'sessionId': aliceSession}),
      ('/api/chat/continue', {'sessionId': aliceSession}),
      (
        '/api/chat/author-note',
        {'authorNote': 'Wrong note', 'strength': 5, 'sessionId': aliceSession},
      ),
      ('/api/chat/theme-overrides', {'sessionId': aliceSession}),
      (
        '/api/chat/reprocess-needs',
        {'index': 0, 'critique': 'redo', 'sessionId': aliceSession},
      ),
      ('/api/chat/reprocess-feelings', {'index': 0, 'sessionId': aliceSession}),
      (
        '/api/chat/revert-needs-reprocess',
        {'index': 0, 'sessionId': aliceSession},
      ),
      ('/api/chat/delete', {'index': 0, 'sessionId': ''}),
    ]) {
      final res = await post(req.$1, req.$2);
      expect(
        res.statusCode,
        409,
        reason: '${req.$1} should reject stale sessionId',
      );
      final payload = jsonDecode(await res.readAsString()) as Map<String, dynamic>;
      expect(
        payload['code'],
        'stale_session',
        reason: '${req.$1} should tag stale_session code',
      );
    }

    // Bob's conversation must remain completely untouched.
    expect(h.chat.currentSessionId, bobSession);
    expect(h.chat.messages.length, 1);
    expect(h.chat.messages.single.text, 'Hello from Bob.');
    expect(h.chat.authorNote, isEmpty);

    // Omitting sessionId remains backward-compatible for callers without a captured session.
    final editWithoutSession = await post('/api/chat/edit', {
      'index': 0,
      'text': 'Legacy edit.',
    });
    expect(editWithoutSession.statusCode, 200);
    expect(h.chat.messages.single.text, 'Legacy edit.');

    // Matching sessionId succeeds on edit, fork, and delete.
    final editOk = await post('/api/chat/edit', {
      'index': 0,
      'text': 'Updated Bob.',
      'sessionId': bobSession,
    });
    expect(editOk.statusCode, 200);
    expect(h.chat.messages.single.text, 'Updated Bob.');

    final forkOk = await post('/api/chat/fork', {
      'index': 0,
      'sessionId': bobSession,
    });
    expect(forkOk.statusCode, 200);
    final forkedSession = h.chat.currentSessionId!;
    expect(forkedSession, isNot(bobSession));

    // Old bobSession is now stale after fork!
    final deleteAfterFork = await post('/api/chat/delete', {
      'index': 0,
      'sessionId': bobSession,
    });
    expect(deleteAfterFork.statusCode, 409);
    expect(h.chat.messages.length, 1);

    // Current forkedSession succeeds.
    final deleteOk = await post('/api/chat/delete', {
      'index': 0,
      'sessionId': forkedSession,
    });
    expect(deleteOk.statusCode, 200);
    expect(h.chat.messages, isEmpty);
  });
}
