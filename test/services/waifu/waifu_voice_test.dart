// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';

void main() {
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
}
