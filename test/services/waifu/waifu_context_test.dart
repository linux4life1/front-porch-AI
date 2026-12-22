// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/ui/waifu/waifu_context_bar.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/opencode/opencode.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';

void main() {
  test(
    'estimates are visibly different from model readings and missing data',
    () {
      String label(int used, bool measured) =>
          waifuContextBarLabel(used: used, budget: 8192, fromApi: measured);
      expect(label(0, false), '— / 8192');
      expect(label(910, false), '≈ 910 / 8192');
      expect(label(910, true), '910 / 8192');
    },
  );

  test('managed launch and restored project share the same budget and working style', () async {
    final root = await Directory.systemTemp.createTemp('coder_settings_');
    addTearDown(() => root.delete(recursive: true));
    final store = WaifuStore(root.path);
    final session =
        WaifuSession(
            folderRoot: root.path,
            coworker: CharacterCard(name: 'Guide'),
          )
          ..interaction = WaifuInteraction.focus
          ..contextBudget = 16384
          ..preserveThinking = true;
    await store.saveLast(session);
    final loaded = (await store.loadSession(session.folderRoot))!;
    expect(loaded.interaction, WaifuInteraction.focus);
    final closet = OpenCodeCloset(root.path);
    final env = openCodeIsolatedEnvironment(closet);
    expect(env['HOME'], closet.homeDir);
    expect(env['XDG_CONFIG_HOME'], closet.homeDir);
    expect(env['npm_config_offline'], 'true');
    await writeWaifuOpenCodeConfig(
      closet: closet,
      coworker: loaded.coworker,
      backend: const OpenCodePorchBackend(
        baseUrl: 'local',
        apiKey: '',
        modelId: 'model',
      ),
      pathMode: loaded.pathMode,
      mode: loaded.mode,
      interaction: loaded.interaction,
      contextBudget: loaded.contextBudget,
      preserveThinking: loaded.preserveThinking,
    );
    final config = jsonDecode(await File(closet.configFilePath).readAsString());
    final model = config['provider']['porch']['models']['model'];
    expect(config['provider']['porch']['options']['includeUsage'], isTrue);
    expect(model['limit']['context'], 16384);
    expect(model['limit']['output'], lessThan(16384));
    expect(config['agent'].keys, unorderedEquals(['plan', 'waifu', 'waifu-report']));
    expect(config['agent']['waifu-report']['permission'], {'*': 'deny'});
    for (final agent in ['plan', 'waifu']) {
      expect(config['agent'][agent]['prompt'], contains('Quiet focus'));
    }
    expect(config['agent']['plan']['permission']['edit'], 'deny');
    expect(config['agent']['waifu']['permission']['edit'], 'ask');
  });

  test('native questions preserve option order and selection rules', () {
    final event = openCodeEventFromJson({
      'type': 'question.asked',
      'properties': {
        'id': 'que_1',
        'sessionID': 'ses_1',
        'questions': [
          {
            'question': 'Which checks?',
            'multiple': true,
            'custom': false,
            'options': [
              {'label': 'Unit'},
              {'label': 'Widget'},
            ],
          },
          {'question': 'Why?', 'options': []},
        ],
      },
    });
    expect(event, isA<OpenCodeQuestionAsked>());
    final questions = (event as OpenCodeQuestionAsked).questions.map(
      WaifuQuestionRequest.fromOpenCode,
    );
    expect(questions.first.choices, ['Unit', 'Widget']);
    expect(questions.first.multiple, isTrue);
    expect(questions.first.custom, isFalse);
    expect(questions.last.custom, isTrue);
    expect(questions.last.multiple, isFalse);
  });

  test('one coding pass separates speech from reasoning and reports completed edits', () async {
    final session = WaifuSession(
      folderRoot: 'project',
      coworker: CharacterCard(name: 'Guide'),
    );
    late final WaifuHarness harness;
    harness = WaifuHarness(
      session: session,
      keepLoaded: (turn) async {
        await turn();
        harness.onTextDelta('notes', thinking: true);
        harness.onTextDelta('abcd');
        for (final status in ['running', 'completed', 'completed', 'error']) {
          final event = openCodeEventFromJson({
            'type': 'message.part.updated',
            'properties': {
              'part': {
                'sessionID': 'active',
                'messageID': 'm1',
                'type': 'tool',
                'tool': 'edit',
                'callID': status == 'error' ? 'failed' : 'edit',
                'state': {
                  'status': status,
                  'input': {
                    'filePath': status == 'error' ? 'failed.txt' : 'a.txt',
                    'oldString': 'before',
                    'newString': 'after',
                  },
                },
              },
            },
          });
          dispatchOpenCodeEvent(event!, harness);
        }
        harness.onIdle();
      },
    );
    await harness.send('review');
    final reply = session.transcript.singleWhere(
      (m) => m.kind == WaifuMsgKind.assistant,
    );
    expect(reply.text.length, 4);
    expect(reply.reasoning.length, 5);
    expect(waifuTurnTouchedPaths(session.turnWrites), ['a.txt']);
    expect(session.turnWrites.single.before, 'before');
    expect(session.turnWrites.single.after, 'after');
    expect(session.turnVerifyPaths, isEmpty);
  });

  test('seat refreshes when context or reasoning preferences change', () {
    final session = WaifuSession(
      folderRoot: 'project',
      coworker: CharacterCard(name: 'Guide'),
    );
    final harness = WaifuHarness(
      session: session,
      backend: const OpenCodePorchBackend(
        baseUrl: 'local',
        apiKey: '',
        modelId: 'model',
      ),
    );
    expect(harness.seat.needsReseat, isFalse);
    session.contextBudget = 16384;
    expect(harness.seat.needsReseat, isTrue);
    session.contextBudget = 8192;
    session.preserveThinking = true;
    expect(harness.seat.needsReseat, isTrue);
  });

  test(
    'compaction without a live session reports failure without losing history',
    () async {
      final session = WaifuSession(
        folderRoot: 'project',
        coworker: CharacterCard(name: 'Guide'),
      );
      session.transcript.add(const WaifuMessage.user('original'));
      session.tokensUsed = 7000;
      await WaifuHarness(session: session).compact();
      expect(session.transcript.last.kind, WaifuMsgKind.stage);
      expect(session.transcript.first.text, 'original');
      expect(session.tokensUsed, 7000);
      expect(session.compactPasses, 0);
    },
  );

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
