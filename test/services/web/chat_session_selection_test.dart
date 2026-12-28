// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/web/facade/chat_facade.dart';
import 'package:front_porch_ai/services/web/streaming/stream_hub.dart';

import '../../helpers/reprocess_needs_harness.dart';

class _RecordingHub extends StreamHub {
  _RecordingHub() : super(const Stream.empty(), () => false);

  final events = <Map<String, dynamic>>[];

  @override
  void broadcast(Map<String, dynamic> event) => events.add(event);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupReprocessPathProviderMock();

  Future<({ReprocessHarness h, _RecordingHub hub, ChatFacade facade, String original})> bootChat() async {
    final h = ReprocessHarness();
    addTearDown(h.dispose);
    await h.boot();
    final card = CharacterCard(name: 'Captain', firstMessage: 'All aboard!');
    await h.repo.addCharacter(card);
    await h.chat.setActiveCharacter(card);
    final hub = _RecordingHub();
    addTearDown(hub.dispose);
    final facade = ChatFacade(h.chat, h.repo, null, hub, null);
    return (h: h, hub: hub, facade: facade, original: h.chat.currentSessionId!);
  }

  void expectSelection(ReprocessHarness h, _RecordingHub hub, String? id) {
    expect(h.chat.currentSessionId, id);
    expect(hub.events.single, {'event': 'chat_updated', 'selectedSessionId': id});
    hub.events.clear();
  }

  test('new, open and fork publish the committed session', () async {
    final env = await bootChat();
    final created = (await env.facade.session(action: 'new'))!;
    expect(created, isNot(env.original));
    expectSelection(env.h, env.hub, created);

    expect(await env.facade.session(sessionId: env.original), env.original);
    expectSelection(env.h, env.hub, env.original);

    final fork = (await env.facade.fork(0))!;
    expect(fork, isNot(env.original));
    expectSelection(env.h, env.hub, fork);
  });

  test('active deletion publishes replacement or null while inactive deletion keeps ordinary refresh', () async {
    final env = await bootChat();
    final created = (await env.facade.session(action: 'new'))!;
    expectSelection(env.h, env.hub, created);

    expect(await env.facade.session(action: 'delete', sessionId: env.original), created);
    expect(env.hub.events.single, {'event': 'chat_updated'});
    env.hub.events.clear();

    final replacement = (await env.facade.session(action: 'delete', sessionId: created))!;
    expect(replacement, isNot(created));
    expectSelection(env.h, env.hub, replacement);

    expect(await env.facade.session(action: 'delete', sessionId: replacement, startReplacement: false), isNull);
    expectSelection(env.h, env.hub, null);
  });
  test('bulk deletion publishes one replacement selection and never restores the deleted chat', () async {
    final env = await bootChat();
    final second = (await env.facade.session(action: 'new'))!;
    expectSelection(env.h, env.hub, second);
    final third = (await env.facade.session(action: 'new'))!;
    expectSelection(env.h, env.hub, third);
    final replacement = await env.facade.session(
      action: 'delete-many',
      sessionIds: [second, third],
    );
    expect(replacement, env.original);
    expectSelection(env.h, env.hub, env.original);
    final sessions = await env.facade.sessions();
    expect(sessions.map((s) => s['id']), [env.original]);
  });
}
