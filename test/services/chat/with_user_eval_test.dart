// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/chat/with_user_eval.dart';
import 'package:front_porch_ai/services/llm_service.dart' show LlmToolCall;
import 'package:front_porch_ai/services/chat/realism_tools.dart';

void main() {
  test('parse true / false / missing', () {
    expect(WithUserEval.parseWithUser('{"with_user": true}'), isTrue);
    expect(WithUserEval.parseWithUser('{"with_user": false}'), isFalse);
    expect(WithUserEval.parseWithUser('{"with_user": "true"}'), isTrue);
    expect(WithUserEval.parseWithUser('{"posture": "on the couch"}'), isNull);
    expect(WithUserEval.parseWithUser(null), isNull);
    expect(WithUserEval.parseWithUser(''), isNull);
  });

  test('prompt never asks the model to move them', () {
    final p = WithUserEval.buildPrompt(
      charName: 'Misty',
      userName: 'Ben',
      reply: 'She sits on her own couch.',
      recentExchange: '',
      stance: 'sitting on her couch at home',
      toolsMode: false,
    );
    expect(p, contains('Do not move anyone'));
    expect(p, contains('Last known position of Misty'));
    expect(p, contains('sitting on her couch at home'));
    expect(p.toLowerCase(), isNot(contains('update to the new context')));
    expect(p.toLowerCase(), isNot(contains("don't jump locations")));
  });

  test('tools transport round-trips the verdict', () {
    expect(toolIsRegistered(kWithUserToolName), isTrue);
    final json = realismToolCallToJson(WithUserEval.kWithUserTool, [
      const LlmToolCall(
        name: 'report_with_user',
        arguments: {'with_user': false},
      ),
    ]);
    expect(WithUserEval.parseWithUser(json), isFalse);
  });

  test('failed detect leaves null (fail closed)', () async {
    final eval = WithUserEval(
      fire:
          ({required debugLabel, required tools, required buildPrompt}) async {
            throw StateError('backend down');
          },
    );
    expect(
      await eval.detect(
        charName: 'Misty',
        userName: 'Ben',
        reply: 'She is home.',
      ),
      isNull,
    );
  });

  test('the prompt breaks into real lines, never a literal backslash-n', () {
    for (final directing in [false, true]) {
      final p = WithUserEval.buildPrompt(
        charName: 'Misty',
        userName: 'Ben',
        reply: 'She waves from the porch.',
        recentExchange: 'Ben: Hi.\nMisty: Hey.',
        stance: 'on the porch',
        toolsMode: false,
        directing: directing,
      );
      expect(p, isNot(contains(r'\n')));
      expect(p, contains('\n\nLast known position of Misty'));
      expect(p, contains('The reply that just happened:\nShe waves'));
    }
  });

  test('group prompt anchors on the shared scene, not a silent user', () {
    final p = WithUserEval.buildPrompt(
      charName: 'Misty',
      userName: 'Ben',
      reply: '*Misty laughs at Nia.*',
      recentExchange: 'Nia: Did you hear that?\nMisty: *laughs*',
      stance: 'on the porch',
      toolsMode: false,
      inGroup: true,
    );
    expect(p, contains('still in the scene right now'));
    expect(p, contains('rest of the cast and Ben'));
    expect(p, contains('have not spoken this turn'));
    expect(p, contains('cast-only exchange is not evidence they are apart'));
    expect(p, isNot(contains('Nobody in this scene is "the user"')));
  });

  test('Director still wins over the group rubric', () {
    final p = WithUserEval.buildPrompt(
      charName: 'Misty',
      userName: 'Ben',
      reply: '*Misty laughs.*',
      recentExchange: '',
      stance: '',
      toolsMode: false,
      directing: true,
      inGroup: true,
    );
    expect(p, contains('Nobody in this scene is "the user"'));
    expect(p, isNot(contains('cast-only exchange')));
  });

  test('the 1:1 prompt is unchanged by the group rubric', () {
    final p = WithUserEval.buildPrompt(
      charName: 'Misty',
      userName: 'Ben',
      reply: 'She sits on her own couch.',
      recentExchange: '',
      stance: '',
      toolsMode: false,
    );
    expect(
      p,
      contains('true ONLY when Misty and Ben are physically in the same place'),
    );
    expect(p, isNot(contains('cast-only exchange')));
    expect(p, isNot(contains('rest of the cast')));
  });

  test('the quiet pulse asks for a shown return, not a silent scene', () {
    final p = WithUserEval.buildPrompt(
      charName: 'Misty',
      userName: 'Ben',
      reply: '',
      recentExchange: 'Nia: *looks at the empty chair.*',
      stance: 'walked out into the rain',
      toolsMode: false,
      inGroup: true,
      quiet: true,
    );
    expect(p, contains('rejoined the scene right now'));
    expect(p, contains('simply not mentioned'));
    expect(p, isNot(contains('cast-only exchange is not evidence')));
    expect(p, isNot(contains('still in the scene right now')));
  });

  test('Director still wins over the quiet pulse rubric', () {
    final p = WithUserEval.buildPrompt(
      charName: 'Misty',
      userName: 'Ben',
      reply: '',
      recentExchange: '',
      stance: '',
      toolsMode: false,
      directing: true,
      inGroup: true,
      quiet: true,
    );
    expect(p, contains('Nobody in this scene is "the user"'));
    expect(p, isNot(contains('rejoined the scene')));
  });

  test('toolsFor selects the group description only in a group', () {
    String description(List<Map<String, dynamic>> tools) =>
        (((tools.first['function'] as Map)['description']) as String);
    expect(
      description(WithUserEval.toolsFor(directing: false, inGroup: true)),
      contains('cast and the user'),
    );
    expect(
      description(WithUserEval.toolsFor(directing: false)),
      contains('physically with the user'),
    );
    expect(
      description(WithUserEval.toolsFor(directing: true, inGroup: true)),
      contains('scene with the cast'),
    );
    expect(
      description(
        WithUserEval.toolsFor(directing: false, inGroup: true, quiet: true),
      ),
      contains('rejoined the scene'),
    );
  });

  test('the group rubric breaks into real lines', () {
    final p = WithUserEval.buildPrompt(
      charName: 'Misty',
      userName: 'Ben',
      reply: 'She waves from the porch.',
      recentExchange: 'Nia: Hi.\nMisty: Hey.',
      stance: 'on the porch',
      toolsMode: false,
      inGroup: true,
    );
    expect(p, isNot(contains(r'\n')));
    expect(p, contains('\n\nLast known position of Misty'));
    expect(p, contains('The reply that just happened:\nShe waves'));
  });
}
