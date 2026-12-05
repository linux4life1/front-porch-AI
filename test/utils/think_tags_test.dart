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
import 'package:front_porch_ai/utils/think_tags.dart';

void main() {
  test('a paired block is removed, an unclosed one strips to the end, and prose survives', () {
    expect(stripThinkTags('<think>reasoning</think>Hello there.'), 'Hello there.');

    // Mid-stream text: everything after the opening tag is still thinking.
    expect(stripThinkTags('<think>unclosed reasoning to end'), '');
    expect(stripThinkTags('Prose first. <think>then reasoning'), 'Prose first.');

    // An orphan closing tag costs only the tag.
    expect(stripThinkTags('</think> The glass of the stern window is cool.'), 'The glass of the stern window is cool.');
    expect(stripThinkTags('Real prose stays.</think>And this too.'), 'Real prose stays.And this too.');

    // Matching is case-insensitive, and plain text is untouched modulo trim.
    expect(stripThinkTags('<THINK>upper</THINK>Kept.'), 'Kept.');
    expect(stripThinkTags('No tags at all.'), 'No tags at all.');

    // Several pairs and a stray closing tag in one message.
    expect(stripThinkTags('<think>a</think>One. <think>b</think>Two.</think>'), 'One. Two.');
  });

  group('splitMessageForEdit / joinMessageEdit', () {
    test('the split keeps thinking and body apart, and the join round-trips them', () {
      final parts = splitMessageForEdit('<think>Let me analyze this.</think>\n"Hello," she said.');
      expect(parts.thinking, 'Let me analyze this.');
      expect(parts.body, '"Hello," she said.');

      // A plain message has no thinking.
      final plain = splitMessageForEdit('Just a reply.');
      expect(plain.thinking, isEmpty);
      expect(plain.body, 'Just a reply.');

      // An unclosed tag treats the rest as thinking.
      final unclosed = splitMessageForEdit('<think>still going');
      expect(unclosed.thinking, 'still going');
      expect(unclosed.body, isEmpty);

      // Joining wraps the tags; blank or whitespace thinking is body only.
      expect(joinMessageEdit(thinking: 'reason', body: 'Body text'), '<think>\nreason\n</think>\nBody text');
      expect(joinMessageEdit(thinking: '  ', body: 'Body only'), 'Body only');
      expect(joinMessageEdit(thinking: '', body: ''), '');

      // The round trip survives a second split.
      const raw = '<think>\nCareful analysis.\n</think>\n*She waves.* "Hi."';
      final split = splitMessageForEdit(raw);
      final again = splitMessageForEdit(joinMessageEdit(thinking: split.thinking, body: split.body));
      expect(again.thinking, 'Careful analysis.');
      expect(again.body, '*She waves.* "Hi."');
    });
  });
}
