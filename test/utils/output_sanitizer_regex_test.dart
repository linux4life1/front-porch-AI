// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Unit tests for the limited regex compiler used by the Output Sanitizer
// find/replace fields. Covers mask expansion, quantifier parsing,
// backreference translation, and end-to-end sanitization.

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/output_sanitizer_rule.dart';
import 'package:front_porch_ai/utils/output_sanitizer_regex.dart';

void main() {
  group('compileFindPattern()', () {
    group('masks', () {
      test('every mask expands to exactly the characters it claims', () {
        final any = RegExp(compileFindPattern(r'\a'));
        expect(any.hasMatch('A'), isTrue);
        expect(any.hasMatch('3'), isTrue);
        expect(any.hasMatch(' '), isTrue);
        expect(any.hasMatch('!'), isTrue);
        expect(any.hasMatch('\x00'), isFalse); // null byte
        expect(any.hasMatch('\x7f'), isFalse); // DEL

        final word = RegExp(compileFindPattern(r'\w'));
        expect(word.hasMatch('a'), isTrue);
        expect(word.hasMatch('Z'), isTrue);
        expect(word.hasMatch('7'), isTrue);
        expect(word.hasMatch(' '), isFalse);
        expect(word.hasMatch('!'), isFalse);

        final digit = RegExp(compileFindPattern(r'\d'));
        expect(digit.hasMatch('0'), isTrue);
        expect(digit.hasMatch('9'), isTrue);
        expect(digit.hasMatch('a'), isFalse);

        final letter = RegExp(compileFindPattern(r'\l'));
        expect(letter.hasMatch('a'), isTrue);
        expect(letter.hasMatch('Z'), isTrue);
        expect(letter.hasMatch('5'), isFalse);
        expect(letter.hasMatch(' '), isFalse);

        final punct = RegExp(compileFindPattern(r'\p'));
        expect(punct.hasMatch(' '), isTrue);
        expect(punct.hasMatch('!'), isTrue);
        expect(punct.hasMatch('.'), isTrue);
        expect(punct.hasMatch('@'), isTrue);
        expect(punct.hasMatch('a'), isFalse);
        expect(punct.hasMatch('5'), isFalse);

        final backslash = RegExp(compileFindPattern(r'\\'));
        expect(backslash.hasMatch(r'\'), isTrue);
        expect(backslash.hasMatch('/'), isFalse);
      });
    });

    group('quantifiers', () {
      test('each quantifier form matches the run length it specifies', () {
        final q = RegExp(compileFindPattern(r'\d?'));
        expect(q.firstMatch(''), isNotNull);
        expect(q.firstMatch('3')!.end, 1);
        expect(q.firstMatch('33')!.end, 1);

        final plus = RegExp(compileFindPattern(r'\d+'));
        expect(plus.firstMatch(''), isNull);
        expect(plus.firstMatch('3')!.end, 1);
        expect(plus.firstMatch('123')!.end, 3);

        final star = RegExp(compileFindPattern(r'\d*'));
        expect(star.firstMatch('')!.end, 0);
        expect(star.firstMatch('3')!.end, 1);
        expect(star.firstMatch('33')!.end, 2);

        final exact = RegExp(compileFindPattern(r'\d{3}'));
        expect(exact.firstMatch('123')!.end, 3);
        expect(exact.firstMatch('12'), isNull);
        expect(exact.firstMatch('1234')!.end, 3);

        final range = RegExp(compileFindPattern(r'\d{2,4}'));
        expect(range.firstMatch('1'), isNull);
        expect(range.firstMatch('12')!.end, 2);
        expect(range.firstMatch('1234')!.end, 4);
        expect(range.firstMatch('12345')!.end, 4);

        final unbounded = RegExp(compileFindPattern(r'\d{3,}'));
        expect(unbounded.firstMatch('12'), isNull);
        expect(unbounded.firstMatch('123')!.end, 3);
        expect(unbounded.firstMatch('1234567')!.end, 7);
      });
    });

    group('literal escaping', () {
      test(
        'meta characters and brackets stay literals, plain text passes through', () {
          for (final ch in [
            '.', '(', ')', '+', '*', '?', '[', ']', '{', '}', '^', r'$', '|',
          ]) {
            expect(
              RegExp(compileFindPattern(ch)).hasMatch(ch), isTrue, reason: 'Should match literal "$ch"',
            );
          }

          // Brackets are escaped, not read as a character class.
          final bracketed = RegExp(compileFindPattern('[test]'));
          expect(bracketed.hasMatch('[test]'), isTrue);
          expect(bracketed.hasMatch('t'), isFalse);
          expect(bracketed.hasMatch('e'), isFalse);

          expect(compileFindPattern(''), isEmpty);

          final plain = RegExp(compileFindPattern('hello'));
          expect(plain.hasMatch('hello'), isTrue);
          expect(plain.hasMatch('Hello'), isFalse);
        },
      );
    });

    group('error cases', () {
      test('every malformed pattern throws FormatException', () {
        expect(
          () => compileFindPattern(r'\'),
          throwsFormatException,
        ); // trailing backslash
        expect(
          () => compileFindPattern(r'\x'), throwsFormatException,
        ); // unknown mask
        expect(() => compileFindPattern(r'\z'), throwsFormatException);
        expect(
          () => compileFindPattern(r'\d{3'), throwsFormatException,
        ); // unclosed quantifier
        expect(
          () => compileFindPattern(r'\d{}'), throwsFormatException,
        ); // empty quantifier
        expect(
          () => compileFindPattern(r'\d{a}'), throwsFormatException,
        ); // non-numeric
        expect(() => compileFindPattern(r'\d{a,b}'), throwsFormatException);
        expect(
          () => compileFindPattern(r'\d{1,2,3}'), throwsFormatException,
        ); // too many commas
        expect(
          () => compileFindPattern(r'\(\d+'), throwsFormatException,
        ); // unclosed group
      });
    });

    group('capture groups', () {
      test('\\( opens a group that a quantifier and nesting build on', () {
        final simple = compileFindPattern(r'\(\d+)');
        expect(simple, r'(\d+)');
        final m = RegExp(simple).firstMatch('abc 123 def');
        expect(m, isNotNull);
        expect(m!.group(1), '123');

        final quantified = compileFindPattern(r'\(\d+)+');
        expect(quantified, r'(\d+)+');
        expect(RegExp(quantified).firstMatch('123')!.end, 3);
        expect(RegExp(quantified).firstMatch('12345')!.end, 5);

        // A raw regex may nest inside the group; its own parens become groups.
        final nested = compileFindPattern(r'\((\w+)\s(\d+))');
        expect(nested, r'((\w+)\s(\d+))');
        final nm = RegExp(nested).firstMatch('hello world 42');
        expect(nm, isNotNull);
        expect(nm!.group(1), 'world 42');
        expect(nm.group(2), 'world');
        expect(nm.group(3), '42');

        // A bare ( with no backslash is still a literal.
        expect(compileFindPattern(r'('), r'\(');
        expect(RegExp(compileFindPattern(r'(')).hasMatch('('), isTrue);
      });
    });
  });

  group('compileReplacePattern()', () {
    test(r'backreferences become \1-style and literal escapes collapse', () {
      expect(compileReplacePattern(r'\1'), r'$1');
      expect(compileReplacePattern(r'\12'), r'$12');
      expect(compileReplacePattern(r'\\'), r'\');
      expect(compileReplacePattern(r'$$'), r'$');
      expect(compileReplacePattern('hello world'), 'hello world');
      expect(compileReplacePattern(r'\1\\$$'), r'$1\$');
      // A single dollar is left alone; only a doubled one collapses.
      expect(compileReplacePattern(r'$1'), r'$1');
    });
  });

  group('isValidFindPattern()', () {
    test(
      'accepts what compiles and rejects what throws, including bad group content', () {
        expect(isValidFindPattern('hello'), isTrue);
        expect(isValidFindPattern(r'\w+'), isTrue);
        expect(isValidFindPattern(r'\d{3}-\d{4}'), isTrue);
        expect(isValidFindPattern(''), isTrue);

        expect(isValidFindPattern(r'\'), isFalse);
        expect(isValidFindPattern(r'\x'), isFalse);
        expect(isValidFindPattern(r'\d{'), isFalse);

        expect(isValidFindPattern(r'\([)'), isFalse);
        expect(isValidFindPattern(r'\((unclosed)'), isFalse);
        expect(isValidFindPattern(r'\((a|b))'), isTrue);
      },
    );
  });

  group('hasNestedQuantifierInGroup()', () {
    test('flags a quantifier applied to a group that itself holds one', () {
      expect(hasNestedQuantifierInGroup(r'\((a+))+'), isTrue);
      expect(hasNestedQuantifierInGroup(r'\(\w*)*'), isTrue);
      expect(hasNestedQuantifierInGroup(r'\((\d+){2,})+'), isTrue);
      // Flagged even when the outer group is unquantified: the inner raw nesting
      // is what the compiler cannot handle.
      expect(hasNestedQuantifierInGroup(r'\((a+)+)'), isTrue);
      expect(hasNestedQuantifierInGroup(r'\(x(\w*)*y)'), isTrue);
      expect(hasNestedQuantifierInGroup(r'\(((a+))+)'), isTrue);

      expect(hasNestedQuantifierInGroup(r'\(\d+)'), isFalse);
      expect(hasNestedQuantifierInGroup(r'\(ab)'), isFalse);
      expect(hasNestedQuantifierInGroup(r'\w+'), isFalse);
      // Safe inner groups stay unflagged.
      expect(hasNestedQuantifierInGroup(r'\((abc)+)'), isFalse);
      expect(hasNestedQuantifierInGroup(r'\((a+)(b+))'), isFalse);
      expect(hasNestedQuantifierInGroup(r'\(\(a+\)+)'), isFalse);
    });
  });

  group('tryCompileRule()', () {
    test(
      'a valid rule yields a case-insensitive regex, an invalid one yields null', () {
        final result = tryCompileRule(r'\w+', r'\1');
        expect(result, isNotNull);
        expect(result!.regex, isA<RegExp>());
        expect(result.replacement, r'$1');
        expect(result.regex.hasMatch('HELLO'), isTrue);
        expect(result.regex.hasMatch('Hello'), isTrue);

        expect(tryCompileRule(r'\x', 'replacement'), isNull);
      },
    );
  });

  group('sanitizeOutput()', () {
    test(
      'rules apply in order, skip what they cannot use, and expand backreferences', () {
        expect(
          sanitizeOutput('she said \u2014 hello', [
            OutputSanitizerRule(id: 0, find: '\u2014', replace: ' - '),
          ]), 'she said  -  hello',
        );
        expect(
          sanitizeOutput('hello world', [
            OutputSanitizerRule(id: 1, find: 'hello', replace: 'goodbye'), OutputSanitizerRule(id: 2, find: 'world', replace: 'earth'),
          ]), 'goodbye earth',
        );
        // An empty find, a malformed find and a rule that matches nothing all pass through.
        expect(
          sanitizeOutput('text', [
            OutputSanitizerRule(id: 3, find: '', replace: 'x'),
          ]), 'text',
        );
        expect(
          sanitizeOutput('text', [
            OutputSanitizerRule(id: 4, find: r'\x', replace: 'x'),
          ]), 'text',
        );
        expect(
          sanitizeOutput('hello', [
            OutputSanitizerRule(id: 5, find: 'xyz', replace: 'abc'),
          ]), 'hello',
        );
        expect(sanitizeOutput('hello', []), 'hello');

        expect(
          sanitizeOutput('aaa bbb aaa', [
            OutputSanitizerRule(id: 6, find: 'aaa', replace: 'xxx'),
          ]), 'xxx bbb xxx',
        );
        expect(
          sanitizeOutput('abc 123 def', [
            OutputSanitizerRule(id: 7, find: r'\(\d+)', replace: r'[\1]'),
          ]), 'abc [123] def',
        );
        // Two groups, and the replacement reorders them.
        expect(
          sanitizeOutput('hello 42', [
            OutputSanitizerRule(
              id: 8, find: r'\(\w+) \(\d+)', replace: r'\2 \1',
            ),
          ]), '42 hello',
        );
        expect(
          sanitizeOutput('abc 123 def', [
            OutputSanitizerRule(id: 9, find: r'\(\d+)', replace: 'NUMBER'),
          ]), 'abc NUMBER def',
        );
        expect(
          sanitizeOutput('hello 123 world', [
            OutputSanitizerRule(id: 10, find: r'\d+', replace: ''),
          ]), 'hello  world',
        );
        // A literal backslash in the find matches a backslash in the text.
        expect(
          sanitizeOutput(r'path\to\file', [
            OutputSanitizerRule(id: 11, find: r'\\', replace: '/'),
          ]), 'path/to/file',
        );
        expect(
          sanitizeOutput('[bold] text [/bold]', [
            OutputSanitizerRule(id: 12, find: '[bold]', replace: '**'),
          ]), '** text [/bold]',
        );

        // 10k chars against 50 rules must not blow up.
        final bigText = 'word ' * 2000;
        final rules = List.generate(
          50, (i) => OutputSanitizerRule(id: 13 + i, find: 'word', replace: 'w$i'),
        );
        expect(sanitizeOutput(bigText, rules), startsWith('w0 '));
      },
    );
  });

  group('OutputSanitizerRule', () {
    test('JSON round-trips stopAfterMatch, and equality ignores the id', () {
      final plain = OutputSanitizerRule(id: 0, find: 'a', replace: 'b');
      expect(plain.stopAfterMatch, isFalse);
      // A false flag is omitted rather than written.
      expect(plain.toJson().containsKey('stop_after_match'), isFalse);

      final flagged = OutputSanitizerRule(
        id: 1, find: 'em', replace: '—', stopAfterMatch: true,
      );
      final json = flagged.toJson();
      expect(json['stop_after_match'], isTrue);
      final restored = OutputSanitizerRule.fromJson(json);
      expect(restored.stopAfterMatch, isTrue);
      expect(restored.find, 'em');
      expect(restored.replace, '—');

      // A missing flag defaults to false and a missing id generates 0.
      final bare = OutputSanitizerRule.fromJson({'find': 'x', 'replace': 'y'});
      expect(bare.stopAfterMatch, isFalse);
      expect(bare.id, 0);
      expect(
        OutputSanitizerRule.fromJson({
          'id': 42, 'find': 'x', 'replace': 'y',
        }).id, 42,
      );

      // Equality compares content, not identity.
      final a = OutputSanitizerRule(id: 1, find: 'x', replace: 'y');
      final b = OutputSanitizerRule(id: 2, find: 'x', replace: 'y');
      expect(a, equals(b));
      final withFlag = OutputSanitizerRule(
        id: 0, find: 'x', replace: 'y', stopAfterMatch: true,
      );
      final same = OutputSanitizerRule(id: 0, find: 'x', replace: 'y');
      expect(same, equals(same));
      expect(a == withFlag, isFalse);
    });
  });

  group('compileSanitizerRules() + sanitizeOutputCompiled()', () {
    test(
      'the compiled path agrees with the one-shot path and drops what it cannot use', () {
        final rules = [
          OutputSanitizerRule(id: 0, find: '—', replace: ' - '), OutputSanitizerRule(id: 1, find: r'foo \(\d+)', replace: r'bar $1'),
        ];
        final compiled = compileSanitizerRules(rules);
        for (final text in ['a—b', 'foo 42', 'plain', 'foo 1—foo 2']) {
          expect(
            sanitizeOutputCompiled(text, compiled), sanitizeOutput(text, rules), reason: 'compiled and one-shot paths must agree on "$text"',
          );
        }

        // Empty-find and malformed rules are dropped at compile time.
        final filtered = compileSanitizerRules([
          OutputSanitizerRule(id: 0, find: '', replace: 'x'),
          OutputSanitizerRule(id: 1, find: r'\d{', replace: 'x'), // malformed
          OutputSanitizerRule(id: 2, find: 'ok', replace: 'fine'),
        ]);
        expect(filtered, hasLength(1));
        expect(sanitizeOutputCompiled('ok', filtered), 'fine');

        expect(
          sanitizeOutputCompiled(
            'a', compileSanitizerRules([
              OutputSanitizerRule(
                id: 0, find: 'a', replace: 'b', stopAfterMatch: true,
              ), OutputSanitizerRule(id: 1, find: 'b', replace: 'c'),
            ]),
          ), 'b',
        );
      },
    );
  });

  group('OutputSanitizerRule.listFromJson()', () {
    test('legacy ids are renumbered and collisions resolved sequentially', () {
      // Every legacy rule parses to id 0, so they get renumbered.
      final renumbered = OutputSanitizerRule.listFromJson([
        {'find': 'a', 'replace': 'b'}, {'find': 'c', 'replace': 'd', 'stop_after_match': true}, {'find': 'e', 'replace': 'f'},
      ]);
      expect(renumbered.map((r) => r.id), [0, 1, 2]);
      expect(renumbered.map((r) => r.find), ['a', 'c', 'e']);
      expect(renumbered[1].stopAfterMatch, isTrue);

      // Distinct ids survive untouched.
      expect(
        OutputSanitizerRule.listFromJson([
          {'id': 7, 'find': 'a', 'replace': 'b'}, {'id': 3, 'find': 'c', 'replace': 'd'},
        ]).map((r) => r.id), [7, 3],
      );

      // A legacy rule collides with an explicit 0, so both move on.
      expect(
        OutputSanitizerRule.listFromJson([
          {'find': 'a', 'replace': 'b'}, {'id': 0, 'find': 'c', 'replace': 'd'},
        ]).map((r) => r.id), [0, 1],
      );

      expect(OutputSanitizerRule.listFromJson([]), isEmpty);
    });
  });

  group('sanitizeOutput with stopAfterMatch', () {
    test(
      'a matching stop rule ends the chain, a non-matching one does not', () {
        expect(
          sanitizeOutput('foo foo', [
            OutputSanitizerRule(
              id: 0, find: 'foo', replace: 'bar', stopAfterMatch: true,
            ), OutputSanitizerRule(id: 1, find: 'bar', replace: 'baz'),
          ]), 'bar bar',
        );
        // The stop rule never fired, so the next rule still runs.
        expect(
          sanitizeOutput('foo', [
            OutputSanitizerRule(
              id: 0, find: 'zzz', replace: 'YYY', stopAfterMatch: true,
            ), OutputSanitizerRule(id: 1, find: 'foo', replace: 'bar'),
          ]), 'bar',
        );
        expect(
          sanitizeOutput('foo', [
            OutputSanitizerRule(
              id: 0, find: 'nomatch', replace: 'nope', stopAfterMatch: true,
            ), OutputSanitizerRule(id: 1, find: 'foo', replace: 'bar'),
          ]), 'bar',
        );
        // Without the flag every rule runs.
        expect(
          sanitizeOutput('foo', [
            OutputSanitizerRule(id: 0, find: 'foo', replace: 'bar'), OutputSanitizerRule(id: 1, find: 'bar', replace: 'baz'),
          ]), 'baz',
        );
        // Several stop rules: the first one that matches wins.
        expect(
          sanitizeOutput('a', [
            OutputSanitizerRule(id: 0, find: 'a', replace: 'b'), OutputSanitizerRule(
              id: 1, find: 'b', replace: 'c', stopAfterMatch: true,
            ), OutputSanitizerRule(id: 2, find: 'c', replace: 'd'),
          ]), 'c',
        );
      },
    );
  });
}
