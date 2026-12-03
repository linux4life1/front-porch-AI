// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/services/chat/pockets.dart';
import 'package:front_porch_ai/services/chat/pockets_eval.dart';
import 'package:front_porch_ai/services/chat/reply_facts_eval.dart';

void main() {
  group('the ops rubric', () {
    test('an offer she ACCEPTS is a pickup, not a non-event', () {
      final rubric = PocketsEval.opsRubric();
      expect(
        rubric.contains('accepting something handed over'),
        isTrue,
        reason:
            'the user handing her something is the only narrated '
            'handover a 1:1 chat has — it must be named as a pickup',
      );
      expect(
        RegExp(r'were offered(?!\s+and did not take)').hasMatch(rubric),
        isFalse,
        reason:
            'a blanket "were offered" exclusion tells the model to '
            'ignore the gift the user just handed over',
      );
    });

    test('an offer left hanging is still ignored', () {
      final rubric = PocketsEval.opsRubric();
      expect(
        rubric.contains('were offered and did not take'),
        isTrue,
        reason:
            'removing the exclusion instead of qualifying it brings '
            'back phantom acquisitions — things merely dangled in front of '
            'her landing in the record',
      );
      for (final excluded in ['mentioned', 'remembered', 'wanted']) {
        expect(rubric.contains(excluded), isTrue, reason: excluded);
      }
    });

    test('accepting a handover is spelled out on the pickup op', () {
      final rubric = PocketsEval.opsRubric();
      final pickupLine = rubric.split('\n').firstWhere((l) => l.trimLeft().startsWith('pickup / drop'));
      expect(pickupLine.contains('accepting something handed over'), isTrue);
    });
  });

  group('the group handover path is untouched', () {
    test('a roster still gets the exact-spelling give instruction', () {
      final rubric = PocketsEval.opsRubric(others: ['Sam', 'Evelyn']);
      expect(rubric.contains('give — handed to someone else'), isTrue);
      expect(rubric.contains('Sam, Evelyn'), isTrue);
      expect(
        rubric.contains('spelled EXACTLY'),
        isTrue,
        reason:
            'the recipient name has to resolve against the roster the '
            'model was shown',
      );
    });

    test('no roster means the model is never invited to name a recipient', () {
      final rubric = PocketsEval.opsRubric();
      expect(rubric.contains('give — handed to someone else'), isTrue);
      expect(
        rubric.contains('spelled EXACTLY'),
        isFalse,
        reason:
            'in a 1:1 there is nobody to name — a "to" nobody can '
            'resolve is a "to" that does nothing',
      );
    });
  });

  test('the fused reply-facts prompt carries the SAME rubric, verbatim', () {
    final standalone = PocketsEval.buildPrompt(
      charName: 'Nina',
      current: Pockets(),
      reply: 'She takes the keys.',
      recentExchange: 'You: here, take my keys.',
      toolsMode: false,
    );
    final fused = ReplyFactsEval.buildPrompt(
      charName: 'Nina',
      reply: 'She takes the keys.',
      recentExchange: 'You: here, take my keys.',
      toolsMode: false,
      askClimax: true,
      pockets: Pockets(),
    );
    final rubric = PocketsEval.opsRubric();
    expect(standalone.contains(rubric), isTrue);
    expect(
      fused.contains(rubric),
      isTrue,
      reason:
          'the fused prompt must compose the shared fragment, not a '
          'drifted copy of it',
    );
  });
}
