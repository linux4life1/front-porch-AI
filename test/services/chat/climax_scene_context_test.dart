// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Front Porch AI is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/services/chat/climax_eval.dart';

void main() {
  String prompt({String reply = 'Closer now, and closer still.', String recent = ''}) =>
      ClimaxEval.buildPrompt(charName: 'Jennifer', reply: reply, recentExchange: recent, toolsMode: false);

  group('the exchange reaches the model', () {
    test('a climax the USER narrated is visible to the check', () {
      final p = prompt(recent: 'You: the wave crests over us both\nJennifer: Closer now.');

      expect(
        p,
        contains('the wave crests'),
        reason:
            'the character rarely narrates her own release in so many '
            'words; if only her reply reaches the model, the answer is false '
            'and the refractory never starts',
      );
    });

    test('it is labelled as context, not as a second thing to score', () {
      final p = prompt(recent: 'You: something\nJennifer: something else');

      expect(p, contains('Recent exchange for context:'));
      expect(
        p.indexOf('The scene:'),
        lessThan(p.indexOf('Recent exchange for context:')),
        reason:
            'the reply under judgement comes first; the exchange follows '
            'it as background',
      );
    });

    test('the reply itself is still the subject', () {
      final p = prompt(reply: 'she shuddered and went limp');

      expect(p, contains('she shuddered and went limp'));
      expect(p, contains('CLIMAX DETECTION'));
    });
  });

  group('an empty exchange changes nothing', () {
    test('no context means no empty section header', () {
      final p = prompt(recent: '');

      expect(p, isNot(contains('Recent exchange for context:')));
      expect(p, contains('CLIMAX DETECTION'));
    });

    test('whitespace-only context is treated as none', () {
      expect(prompt(recent: '   \n  '), isNot(contains('Recent exchange')));
    });
  });

  test('the parameter is REQUIRED, so it cannot be dropped again silently', () {
    expect(
      () => ClimaxEval.buildPrompt(charName: 'Jennifer', reply: 'x', recentExchange: '', toolsMode: false),
      returnsNormally,
    );
  });
}
