// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:io';

import 'package:front_porch_ai/services/opencode/opencode.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';

void main() {
  test('interactive speakers can ask questions while the report agent stays tool-free', () {
    final config = buildWaifuOpenCodeConfigMap(
      closet: OpenCodeCloset('support'),
      coworker: CharacterCard(name: 'Clover'),
      backend: const OpenCodePorchBackend(
        baseUrl: 'http://localhost',
        apiKey: '',
        modelId: 'local',
      ),
      pathMode: WaifuPathMode.folderJail,
      mode: WaifuMode.build,
    );
    final agents = config['agent'];
    expect(agents['waifu']['permission']['question'], 'allow');
    expect(agents['plan']['permission']['question'], 'allow');
    expect(agents['plan']['permission']['edit'], 'deny');
    expect(agents['waifu']['permission']['edit'], 'ask');
    expect(agents['waifu-report']['permission'], {'*': 'deny'});
    expect(config['permission'], isNot(contains('question')));
  });
  test('a reopened card keeps greeting diction and resolves speaker macros in both modes', () async {
    final root = await Directory.systemTemp.createTemp('voice-');
    addTearDown(() => root.delete(recursive: true));
    final store = WaifuStore(root.path);
    final card = CharacterCard(
      name: 'Clover',
      personality: '{{char}} is wry',
      description: '{{char}} loves puzzles',
      firstMessage: '{{char}}: Tea first, detective?',
    );
    final s = WaifuSession(folderRoot: root.path, coworker: card);
    s.transcript.addAll(const [
      WaifuMessage.user('Check'),
      WaifuMessage.tool(name: 'read', output: 'a.dart', ok: true),
      WaifuMessage.assistant(''),
      WaifuMessage.tool(name: 'edit', output: 'a.dart', ok: false),
      WaifuMessage.user('Next'),
      WaifuMessage.assistant('Checking'),
    ]);
    await store.saveLast(s);
    final restored = (await store.loadLast())!;
    expect(restored.transcript[2].chips.map((chip) => chip.ok), [true, false]);
    expect(restored.transcript.last.chips, isEmpty);
    for (final prompt in [
      buildWaifuPlanAgentPrompt(restored.coworker),
      buildWaifuOpenCodeAgentPrompt(restored.coworker),
    ]) {
      expect(prompt, contains('Tea first, detective?'));
      expect(prompt, contains('Clover is wry'));
      expect(prompt, contains('Clover loves puzzles'));
      expect(prompt, isNot(contains('{{char}}')));
    }
  });

  test('teammate remote backends are declared as extra OpenCode providers', () {
    final config = buildWaifuOpenCodeConfigMap(
      closet: OpenCodeCloset('support'),
      coworker: CharacterCard(name: 'Clover'),
      backend: const OpenCodePorchBackend(
        baseUrl: 'http://localhost:8000/v1',
        apiKey: 'x',
        modelId: 'shared-model',
      ),
      pathMode: WaifuPathMode.folderJail,
      mode: WaifuMode.build,
      teamProviders: const [
        WaifuTeamProvider(
          id: 'porch_team0',
          name: 'Nano-GPT',
          baseUrl: 'https://nano-gpt.com/api/v1',
          apiKey: 'secret',
          models: ['deepseek-v3'],
        ),
      ],
    );
    final providers = config['provider'] as Map<String, dynamic>;
    expect(providers.keys, containsAll(<String>['porch', 'porch_team0']));
    expect(
      config['enabled_providers'],
      containsAll(<String>['porch', 'porch_team0']),
    );
    final team = providers['porch_team0'] as Map<String, dynamic>;
    expect(
      (team['options'] as Map<String, dynamic>)['baseURL'],
      'https://nano-gpt.com/api/v1',
    );
    expect(
      (team['models'] as Map<String, dynamic>).keys,
      contains('deepseek-v3'),
    );
    // The agent default stays on the shared provider; per-turn overrides route
    // a teammate's own backend.
    expect(
      (config['agent'] as Map<String, dynamic>)['waifu']['model'],
      'porch/shared-model',
    );
  });

  test('no teammate backends means the config is exactly as before', () {
    final config = buildWaifuOpenCodeConfigMap(
      closet: OpenCodeCloset('support'),
      coworker: CharacterCard(name: 'Clover'),
      backend: const OpenCodePorchBackend(
        baseUrl: 'http://localhost:8000/v1',
        apiKey: 'x',
        modelId: 'shared-model',
      ),
      pathMode: WaifuPathMode.folderJail,
      mode: WaifuMode.build,
    );
    expect(config['enabled_providers'], ['porch']);
    expect((config['provider'] as Map<String, dynamic>).keys, [
      'porch',
    ], reason: 'no teammate backends means no extra provider blocks');
    expect(
      (config['agent'] as Map<String, dynamic>)['waifu']['model'],
      'porch/shared-model',
    );
  });
}
