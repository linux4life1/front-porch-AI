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

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/services/chat/climax_eval.dart';
import 'package:front_porch_ai/services/chat/reply_facts_eval.dart';
import 'package:front_porch_ai/services/chat/realism_tools.dart';
import 'package:front_porch_ai/services/llm_service.dart' show LlmToolCall;

List<String> _requiredOf(List<Map<String, dynamic>> tools) =>
    ((tools.single['function'] as Map)['parameters'] as Map)['required'] as List<String>;

Map<String, dynamic> _propsOf(List<Map<String, dynamic>> tools) =>
    ((tools.single['function'] as Map)['parameters'] as Map)['properties'] as Map<String, dynamic>;

void main() {
  group('the climax check must force a verdict', () {
    test('is_climax is required, not optional', () {
      expect(
        _requiredOf(ClimaxEval.tools),
        contains('is_climax'),
        reason:
            'optional means the model may skip it, and skipping reads as '
            '"no climax" — the refractory then never starts and Lust stays '
            'pinned at 100 forever',
      );
    });

    test('refractory_turns is required alongside it', () {
      expect(_requiredOf(ClimaxEval.tools), contains('refractory_turns'));
    });

    test('every required field actually exists in the schema', () {
      final props = _propsOf(ClimaxEval.tools);
      for (final key in _requiredOf(ClimaxEval.tools)) {
        expect(props.containsKey(key), isTrue, reason: '"$key" is demanded but not defined');
      }
    });

    test('a tool call carrying the verdict survives the trip to flat JSON', () {
      final json = realismToolCallToJson(ClimaxEval.kClimaxTool, [
        LlmToolCall(
          name: ClimaxEval.kClimaxTool,
          arguments: const {
            'hunger_delta': 80,
            'energy_delta': -40,
            'hygiene_delta': -15,
            'fun_delta': 60,
            'social_delta': 55,
            'bladder_delta': 0,
            'comfort_delta': 45,
            'reason': 'first orgasm ever',
            'is_climax': true,
            'refractory_turns': 6,
          },
        ),
      ]);

      expect(json, isNotNull);
      final decoded = jsonDecode(json!) as Map<String, dynamic>;
      expect(decoded['is_climax'], isTrue);
      expect(decoded['refractory_turns'], 6);
    });

    test('a string "true" from a loose backend still reads as a climax', () {
      final json = realismToolCallToJson(ClimaxEval.kClimaxTool, [
        LlmToolCall(name: ClimaxEval.kClimaxTool, arguments: const {'reason': 'came hard', 'is_climax': 'true'}),
      ]);
      expect((jsonDecode(json!) as Map)['is_climax'], isTrue);
    });
  });

  group('the mutual field rides the same verdict (PR 5)', () {
    test('user_climaxed is defined and required on the climax tool', () {
      final props = ((ClimaxEval.tools.single['function'] as Map)['parameters'] as Map)['properties'] as Map;
      expect(props, contains('user_climaxed'));
      expect((props['user_climaxed'] as Map)['type'], 'boolean');
      expect(
        _requiredOf(ClimaxEval.tools),
        containsAll(['is_climax', 'refractory_turns', 'user_climaxed']),
        reason:
            'optional means never emitted — the exact hole that turned '
            'climax detection off on every tools-capable backend once',
      );
    });

    test('the fused tool demands it only when the climax question is asked', () {
      final asked = kReplyFactsToolsFor(askClimax: true, askPockets: false, askPosture: false);
      expect(_requiredOf(asked), contains('user_climaxed'));
      final silent = kReplyFactsToolsFor(askClimax: false, askPockets: true, askPosture: false);
      expect(
        _requiredOf(silent),
        isNot(contains('user_climaxed')),
        reason: 'a disabled feature must not be demanded of the model',
      );
      expect(_requiredOf(silent), contains('inventory_ops'));
    });

    test('the registry whitelist carries it — transport drops the rest', () {
      expect(realismToolFieldsByTool[ClimaxEval.kClimaxTool], contains('user_climaxed'));
      expect(
        realismToolFieldsByTool[kReplyFactsToolName],
        contains('user_climaxed'),
        reason:
            'an unregistered tool or key is dropped and the feature falls '
            'back to text (or to nothing) on every tools backend, silently',
      );
    });

    test('the rubric and the text floor both ask for the flag', () {
      expect(ClimaxEval.rubric('Nia'), contains('user_climaxed'));
      expect(
        ClimaxEval.buildPrompt(charName: 'Nia', reply: 'x', recentExchange: '', toolsMode: false),
        contains('"user_climaxed"'),
        reason: 'the no-tools floor names every key or loose models skip it',
      );
      expect(ClimaxEval.rubric('Nia'), isNot(contains('{{user}}')));
      expect(kClimaxFields['user_climaxed']!['description']!, isNot(contains('{{user}}')));
    });

    test('parseUserClimaxed is lenient in, strict by absence', () {
      expect(ClimaxEval.parseUserClimaxed('{"user_climaxed":true}'), isTrue);
      expect(ClimaxEval.parseUserClimaxed('{"user_climaxed":"true"}'), isTrue);
      expect(ClimaxEval.parseUserClimaxed('{"user_climaxed":"yes"}'), isTrue);
      expect(ClimaxEval.parseUserClimaxed('{"user_climaxed":"Yes"}'), isTrue);
      expect(ClimaxEval.parseUserClimaxed('{"user_climaxed":false}'), isFalse);
      expect(
        ClimaxEval.parseUserClimaxed('{"is_climax":true,"refractory_turns":6}'),
        isFalse,
        reason: 'a missing key is never assumed — the mutual beat is opt-in',
      );
      expect(ClimaxEval.parseUserClimaxed('nonsense'), isFalse);
      expect(ClimaxEval.parseUserClimaxed(null), isFalse);
    });

    test('a real false field cannot be flipped by a later quote, '
        'nor a word match by half', () {
      expect(
        ClimaxEval.parseUserClimaxed(
          '{"user_climaxed":false,"posture":"lying still — she wrote '
          '\\"user_climaxed\\": true would be wrong here"}',
        ),
        isFalse,
        reason: 'the real field is first; the quote is prose',
      );
      expect(ClimaxEval.parseUserClimaxed('{"user_climaxed":"yesterday"}'), isFalse);
      expect(ClimaxEval.parseUserClimaxed('{"user_climaxed":"truest"}'), isFalse);
    });

    test('the fused TEXT floor names the key too', () {
      final asked = ReplyFactsEval.buildPrompt(
        charName: 'Nia',
        reply: 'x',
        recentExchange: '',
        toolsMode: false,
        askClimax: true,
      );
      expect(asked, contains('"refractory_turns", "user_climaxed". '));
      final silent = ReplyFactsEval.buildPrompt(
        charName: 'Nia',
        reply: 'x',
        recentExchange: '',
        toolsMode: false,
        askClimax: false,
      );
      expect(silent, isNot(contains('"user_climaxed"')), reason: 'a disabled feature must not be asked of the model');
    });
  });
}
