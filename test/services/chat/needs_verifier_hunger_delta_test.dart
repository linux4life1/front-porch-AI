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

import 'package:front_porch_ai/services/chat/chat.dart' show RealismVerification, evalJsonBool, evalJsonInt;

RealismVerification _verifier() {
  return RealismVerification(
    fireLLMEval: (p, {onChunk}) async => null,
    stripThinkBlocks: (s) => s,
    extractJsonInt: evalJsonInt,
    extractJsonBool: evalJsonBool,
    getActiveCharacter: () => null,
    getActiveGroup: () => null,
    getIsObserverMode: () => false,
    getUserName: () => 'You',
    getMessages: () => const [],
    getRealismVerificationEnabled: () => true,
    getVerificationMaxReprocesses: () => 1,
    getVerificationStrictness: () => 3,
  );
}

void main() {
  group('needs verifier hunger rule (hunger_delta key)', () {
    test('an out-of-scene hunger_delta spike is corrected to ±2', () async {
      final r = await _verifier().verify(
        evalKind: 'needs_impact',
        rawOutput: '{"hunger_delta": 20, "reason": "just chatting"}',
        sceneResponse: 'we sat on the porch and swapped stories',
      );
      expect(
        r.status,
        'corrected',
        reason:
            'THE BUG. Probing the plain key "hunger" against real output '
            '(which says "hunger_delta") extracts nothing, h stays 0, and a '
            '+20 hunger swing in a scene with no food sails through as '
            '"accepted".',
      );
      expect(r.correctedRaw, contains('"hunger_delta": 2'));
      expect(r.correctedRaw, isNot(contains('20')));
    });

    test('a hunger drop without eat or food is a second charge and is corrected', () async {
      final r = await _verifier().verify(
        evalKind: 'needs_impact',
        rawOutput: '{"hunger_delta": -20, "reason": "starving suddenly"}',
        sceneResponse: 'we sat on the porch and swapped stories',
      );
      expect(
        r.status,
        'corrected',
        reason:
            'Needs v2 (2026-10-06): the clock charges the span in code '
            '(needs_wear.dart), so a judge drop with nothing in the scene '
            'to cost it would charge the beat twice. The 2026-09-29 rule '
            'that let a drop through as "the beat" is reversed with it.',
      );
      expect(r.correctedRaw, contains('"hunger_delta": -2'));
      expect(r.correctedRaw, isNot(contains('-20')));
    });

    test('the plain "hunger" key remains a live fallback', () async {
      final r = await _verifier().verify(
        evalKind: 'needs_impact',
        rawOutput: '{"hunger": 20, "reason": "just chatting"}',
        sceneResponse: 'we sat on the porch and swapped stories',
      );
      expect(r.status, 'corrected');
      expect(r.correctedRaw, contains('"hunger": 2'));
    });

    test('a scene that actually involves eating is left alone', () async {
      final r = await _verifier().verify(
        evalKind: 'needs_impact',
        rawOutput: '{"hunger_delta": -20, "reason": "a full dinner"}',
        sceneResponse: 'she eats the whole plate of biscuits',
      );
      expect(r.status, 'accepted');
      expect(r.correctedRaw, contains('-20'));
    });

    test('a within-threshold delta is left alone', () async {
      final r = await _verifier().verify(
        evalKind: 'needs_impact',
        rawOutput: '{"hunger_delta": -5, "reason": "a long evening"}',
        sceneResponse: 'we sat on the porch and swapped stories',
      );
      expect(r.status, 'accepted');
    });
  });
}
