// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/opencode/opencode.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';

void main() {
  test(
    'tool updates contribute at most three unique asides only in Chatty',
    () {
      for (final style in WaifuInteraction.values) {
        final s =
            WaifuSession(
                folderRoot: 'test',
                coworker: CharacterCard(name: 'Clover'),
              )
              ..interaction = style
              ..running = true;
        final harness = WaifuHarness(session: s);
        for (final id in ['1', '1', '2', '3', '4']) {
          for (final pending in [true, false]) {
            dispatchOpenCodeEvent(
              OpenCodeToolEvent(
                sessionId: 's',
                name: 'read',
                detail: 'a.dart',
                callId: id,
                messageId: 'm$id',
                pending: pending,
                ok: !pending,
                input: {'coworkerLine': 'line $id'},
              ),
              harness,
            );
          }
        }
        final msg = s.transcript.singleWhere(
          (m) => m.kind == WaifuMsgKind.assistant,
        );
        expect(msg.chips, hasLength(4));
        expect(
          msg.text.split('\n').where((l) => l.isNotEmpty),
          hasLength(style == WaifuInteraction.chatty ? 3 : 0),
        );
        expect(s.transcript.where((m) => m.isUser), isEmpty);
      }
    },
  );
  test('copied greetings and unrelated tool inputs stay out of dialogue', () {
    final s =
        WaifuSession(
            folderRoot: 'test',
            coworker: CharacterCard(
              name: 'Clover',
              firstMessage: 'Captain! Hand me the little brass wrench.',
            ),
          )
          ..interaction = WaifuInteraction.chatty
          ..running = true;
    final harness = WaifuHarness(session: s);
    for (final tool in ['read', 'bash']) {
      harness.onToolInput(
        OpenCodeToolEvent(
          sessionId: 's',
          name: tool,
          detail: 'a.dart',
          callId: tool,
          ok: false,
          pending: true,
          input: {
            'coworkerLine': tool == 'read'
                ? 'Hand me the little brass wrench.'
                : 'extra',
          },
        ),
      );
    }
    expect(s.transcript, isEmpty);
    harness.onToolInput(
      const OpenCodeToolEvent(
        sessionId: 's',
        name: 'read',
        detail: 'a.dart',
        callId: 'read',
        ok: false,
        pending: true,
        input: {'coworkerLine': 'Checking the import.'},
      ),
    );
    expect(s.transcript.single.kind, WaifuMsgKind.assistant);
  });
  test('meter preference survives reopening the project', () async {
    final root = await Directory.systemTemp.createTemp('waifu-meter');
    addTearDown(() => root.delete(recursive: true));
    final store = WaifuStore(root.path);
    final s = WaifuSession(
      folderRoot: root.path,
      coworker: CharacterCard(name: 'Clover'),
    )..showTokenCounts = true;
    await store.saveLast(s);
    expect((await store.loadLast())!.showTokenCounts, isTrue);
    s.showTokenCounts = false;
    await store.saveLast(s);
    expect((await store.loadSession(root.path))!.showTokenCounts, isFalse);
  });
}
