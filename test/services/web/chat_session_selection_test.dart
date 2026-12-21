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

  test('history publishes the committed session on new, open, fork and active deletion only', () async {
    final h = ReprocessHarness();
    addTearDown(h.dispose);
    await h.boot();
    final card = CharacterCard(name: 'Captain', firstMessage: 'All aboard!');
    await h.repo.addCharacter(card);
    await h.chat.setActiveCharacter(card);
    final hub = _RecordingHub();
    addTearDown(hub.dispose);
    final facade = ChatFacade(h.chat, h.repo, null, hub, null);
    void expectSelection(String? id) {
      expect(h.chat.currentSessionId, id);
      expect(hub.events.single, {'event': 'chat_updated', 'selectedSessionId': id});
      hub.events.clear();
    }

    final original = h.chat.currentSessionId!;
    final created = (await facade.session(action: 'new'))!;
    expect(created, isNot(original));
    expectSelection(created);
    expect(await facade.session(sessionId: original), original);
    expectSelection(original);
    final fork = (await facade.fork(0))!;
    expect(fork, isNot(original));
    expectSelection(fork);
    expect(await facade.session(action: 'delete', sessionId: created), fork);
    expect(hub.events.single, {'event': 'chat_updated'});
    hub.events.clear();
    final replacement = (await facade.session(action: 'delete', sessionId: fork))!;
    expect(replacement, isNot(fork));
    expectSelection(replacement);
    expect(await facade.session(action: 'delete', sessionId: replacement, startReplacement: false), isNull);
    expectSelection(null);
  });
}
