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
import 'package:front_porch_ai/services/chat/pockets_eval.dart';
import 'package:front_porch_ai/services/chat/realism_tools.dart';
import 'package:front_porch_ai/services/llm_service.dart' show LlmToolCall;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const declaredTools = <String>[
    kRelationshipTool,
    kEmotionalTool,
    kNarrativeTool,
    kOneShotTool,
    kNeedsImpactTool,
    kSceneTimeTool,
    kExpressionTool,
    kCastDetectTool,
    kClimaxToolName,
    kPocketsToolName,
  ];

  group('every declared tool can actually convert', () {
    for (final tool in declaredTools) {
      test('$tool is registered in the converter', () {
        final json = realismToolCallToJson(tool, [
          LlmToolCall(name: tool, arguments: const {'__probe__': 'x'}),
        ]);

        expect(() => json, returnsNormally, reason: 'conversion must never throw');
        expect(
          toolIsRegistered(tool),
          isTrue,
          reason:
              'unregistered means realismToolCallToJson returns null for '
              'EVERY call to $tool, so it silently uses the text transport '
              'forever and the tools probe is wasted on every turn',
        );
      });
    }
  });

  group('a real call round-trips for the two newest tools', () {
    test('Pockets: an array of ops survives intact', () {
      final json = realismToolCallToJson(PocketsEval.kPocketsTool, [
        const LlmToolCall(
          name: 'report_inventory',
          arguments: {
            'inventory_ops': [
              {'op': 'pickup', 'item': 'car keys'},
              {'op': 'update', 'item': 'dress', 'state': 'rain-soaked'},
            ],
          },
        ),
      ]);

      expect(json, isNotNull, reason: 'this returned null before the fix');
      final ops = PocketsEval.parseOps(json);
      expect(
        ops,
        hasLength(2),
        reason:
            'stringifying the elements would yield Dart map literals, '
            'which do not decode and are dropped — worse than not converting',
      );

      final decoded = jsonDecode(json!) as Map<String, dynamic>;
      final first = (decoded['inventory_ops'] as List).first;
      expect(first, isA<Map>(), reason: 'the op must still be an object, not its toString()');
      expect(first['item'], 'car keys');
    });

    test('Climax: the verdict survives', () {
      final json = realismToolCallToJson(ClimaxEval.kClimaxTool, [
        const LlmToolCall(name: 'report_climax', arguments: {'is_climax': true, 'refractory_turns': 6}),
      ]);

      expect(ClimaxEval.parseRefractory(json), 6);
    });

    test('a volunteered dead field is dropped; real fields survive', () {
      final json = realismToolCallToJson(kNeedsImpactTool, [
        const LlmToolCall(
          name: 'report_needs_impact',
          arguments: {
            'activities': ['sexual', 'messy'],
            'energy_delta': -12,
          },
        ),
      ]);

      expect(
        json,
        isNot(contains('activities')),
        reason:
            'the schema no longer declares it, so the unknown-key filter '
            'must drop it — surviving here would mean the dead field costs '
            'output tokens again',
      );
      expect(json, contains('"energy_delta":-12'));
    });
  });
}
