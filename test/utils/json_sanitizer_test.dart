// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/utils/json_sanitizer.dart';

void main() {
  group('JsonSanitizer.sanitize()', () {
    // One pass over every input the sanitizer accepts, each row a distinct
    // cleaning rule. The unclosed-think row is the only one that yields ''.
    test('every documented cleaning rule produces the expected output', () {
      const cases = <(String, String)>[
        // fenced blocks
        ('```json\n{"key": "value"}\n```', '{"key": "value"}'),
        ('```\n{"key": "value"}\n```', '{"key": "value"}'),
        // think tags, including the model-hallucinated spelling
        (
          '<thinking>Analysis...</thinking>{"key": "value"}',
          '{"key": "value"}',
        ),
        ('<ink>thinking...</ink>{"key": "value"}', '{"key": "value"}'),
        (
          '<thinking>\nStep 1: Analyze\nStep 2: Conclude\n</thinking>{"result": true}',
          '{"result": true}',
        ),
        // an unclosed tag is greedy and eats everything after it
        ('<thinking>Analysis is ongoing\n{"key": "value"}', ''),
        // surrounding prose and marker labels
        ('Here is your JSON: {"key": "value"} done', '{"key": "value"}'),
        ('JSON:\n{"key": "value"}', '{"key": "value"}'),
        (
          'Before <thinking>...</thinking>{"key": "value"} after',
          '{"key": "value"}',
        ),
        (
          'JSON:\n{"first": true} JSON:\n{"second": false}',
          '{"first": true} JSON:\n{"second": false}',
        ),
        // trailing commas
        ('{"key": "value",}', '{"key": "value"}'),
        ('["a", "b",]', '["a", "b"]'),
        ('{"a": 1, "b": 2,}', '{"a": 1, "b": 2}'),
        ('{"a": {"b": {"c": 1,},},}', '{"a": {"b": {"c": 1}}}'),
        (
          '{"items": [1, 2,], "meta": {"count": 3,},}',
          '{"items": [1, 2], "meta": {"count": 3}}',
        ),
        ('{"items": ["a", "b",]}', '{"items": ["a", "b"]}'),
        // literal control characters inside strings
        ('{"key": "line1\nline2"}', '{"key": "line1\\nline2"}'),
        ('{"key": "col1\tcol2"}', '{"key": "col1\\tcol2"}'),
        ('{"key": "line1\rline2"}', '{"key": "line1\\rline2"}'),
        // left alone
        ('{\n"key": "value"\n}', '{\n"key": "value"\n}'),
        ('', ''),
        ('{"key": "value"}', '{"key": "value"}'),
        (
          '```json\n{"outer": {"inner": "value"}}\n```',
          '{"outer": {"inner": "value"}}',
        ),
        (r'{"key": "He said \"hello\""}', r'{"key": "He said \"hello\""}'),
      ];
      for (final (input, expected) in cases) {
        expect(
          JsonSanitizer.sanitize(input),
          expected,
          reason: 'input: $input',
        );
      }
    });
  });

  group('JsonSanitizer.tryParse()', () {
    test('parses every shape it accepts and rejects everything else', () {
      expect(JsonSanitizer.tryParse('{"key": "value"}'), {'key': 'value'});
      expect(JsonSanitizer.tryParse('```json\n{"key": "value"}\n```'), {
        'key': 'value',
      });
      expect(JsonSanitizer.tryParse('{"key": "value",}'), {'key': 'value'});
      expect(
        JsonSanitizer.tryParse(
          '<thinking>Let me think...</thinking>\n{"answer": 42}',
        ),
        {'answer': 42},
      );
      expect(JsonSanitizer.tryParse('{"outer": {"inner": {"deep": true}}}'), {
        'outer': {
          'inner': {'deep': true},
        },
      });

      // Rejections: not an object, or nothing to parse.
      expect(JsonSanitizer.tryParse('not json at all'), isNull);
      expect(JsonSanitizer.tryParse(''), isNull);
      expect(JsonSanitizer.tryParse('hello world'), isNull);
      expect(
        JsonSanitizer.tryParse('[1, 2, 3]'),
        isNull,
      ); // arrays are refused, Map only
    });

    test(
      'mixed types, escaped quotes and escaped newlines survive the round trip',
      () {
        final mixed = JsonSanitizer.tryParse(
          '{"name": "test", "count": 5, "active": true, "tags": ["a", "b"]}',
        );
        expect(mixed?['name'], 'test');
        expect(mixed?['count'], 5);
        expect(mixed?['active'], true);
        expect(mixed?['tags'], ['a', 'b']);

        // The sanitizer escapes the literal quote, json.decode unescapes it back.
        expect(
          JsonSanitizer.tryParse(r'{"quote": "She said \"hello\""}')?['quote'],
          'She said "hello"',
        );
        expect(
          JsonSanitizer.tryParse('{"text": "line1\nline2"}')?['text'],
          'line1\nline2',
        );
      },
    );
  });
}
