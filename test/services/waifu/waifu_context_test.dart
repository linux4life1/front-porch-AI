// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/opencode/opencode.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';

void main() {
  test('context follows the latest step, including a smaller voice pass', () {
    final session = WaifuSession(
      folderRoot: 'project',
      coworker: CharacterCard(name: 'Guide'),
    );
    final harness = WaifuHarness(session: session);
    final parser = OpenCodeSseParser();
    void pump(String type, Map<String, dynamic> properties) {
      final json = jsonEncode({'type': type, 'properties': properties});
      for (final event in parser.add('data: $json\n\n')) {
        if (event is OpenCodeSessionTokens && event.sessionId == 'active') {
          dispatchOpenCodeEvent(event, harness);
        }
      }
    }

    pump('message.part.updated', {
      'part': {
        'type': 'step-finish',
        'sessionID': 'active',
        'tokens': {
          'input': 400,
          'output': 30,
          'cache': {'read': 120, 'write': 50},
        },
      },
    });
    expect(session.tokensUsed, 600);
    expect(session.tokensFromApi, isTrue);
    void message(String id, String role, int total) {
      pump('message.updated', {
        'info': {
          'role': role,
          'sessionID': id,
          'tokens': {'total': total, 'input': 10},
        },
      });
    }

    message('active', 'assistant', 355);
    message('other', 'assistant', 800);
    message('active', 'user', 900);
    pump('session.updated', {
      'sessionID': 'active',
      'tokens': {'input': 955},
    });
    expect(session.tokensUsed, 355);
  });

  test(
    'nested session IDs keep tool and reasoning events in their own session',
    () {
      OpenCodeBusEvent? part(String type) => openCodeEventFromJson({
        'type': 'message.part.updated',
        'properties': {
          'part': {'sessionID': 'other', 'type': type, 'text': 'abcd'},
        },
      });
      expect((part('tool') as OpenCodeToolEvent).sessionId, 'other');
      expect((part('reasoning') as OpenCodeTextDelta).sessionId, 'other');
    },
  );

  test('unmetered turns advance the estimate until usage arrives', () async {
    final session = WaifuSession(
      folderRoot: 'project',
      coworker: CharacterCard(name: 'Guide'),
    )..tokensUsed = 3200;
    late final WaifuHarness harness;
    harness = WaifuHarness(
      session: session,
      keepLoaded: (turn) async {
        await turn();
        harness.onTextDelta('abcd' * 5);
        harness.onTool(name: 'read', detail: 'abcd' * 2, ok: true);
      },
    );
    await harness.send('abcd' * 20);
    expect(session.tokensUsed, 3227);
    expect(session.tokensFromApi, isFalse);
    harness.onTokens(promptTokens: 4000, outputTokens: 20);
    await harness.send('abcd' * 3);
    expect(session.tokensUsed, 4030);
    expect(session.tokensFromApi, isFalse);
  });
}
