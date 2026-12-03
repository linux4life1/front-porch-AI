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

import 'llm_eval_engine_test.dart' show createTestLlmEvalEngine;

void main() {
  group('stripThinkBlocks — all three think-tag leak shapes', () {
    test('orphan closing tag: reasoning before it is dropped', () {
      final e = createTestLlmEvalEngine();
      const raw =
          'Let me weigh this. Maybe "relationship_delta": 2? No, this '
          'deserves more.\n</think>\n{"relationship_delta": 9, "trust_delta": 3}';

      final stripped = e.stripThinkBlocks(raw);

      expect(stripped, '{"relationship_delta": 9, "trust_delta": 3}');
      expect(
        e.extractJsonInt(stripped, 'relationship_delta'),
        9,
        reason: 'the final JSON must win, never the mid-think draft',
      );
    });

    test('balanced and unclosed shapes still behave as before', () {
      final e = createTestLlmEvalEngine();
      expect(e.stripThinkBlocks('<think>draft 2</think>{"trust_delta": 7}'), '{"trust_delta": 7}');
      expect(e.stripThinkBlocks('{"trust_delta": 7}<think>still musing'), '{"trust_delta": 7}');
    });

    test('nothing after the orphan tag leaves the text for the raw fallback', () {
      final e = createTestLlmEvalEngine();
      const raw = 'thinking out loud, no answer yet</think>';
      expect(
        e.stripThinkBlocks(raw),
        isNotEmpty,
        reason:
            'call sites fall back to raw only when the strip empties; '
            'blanking a reply with no JSON at all would skip the eval',
      );
    });
  });
}
