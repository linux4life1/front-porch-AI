// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The test-quality census guard — the CI codification of the maintainer's rule:
// "never again a bunch of tests that don't actually assert anything, and no
// test can ever just test one widget/assertion." PR #788 collapsed single-case
// tests into grouped multi-assertion tests (42->9, 83->14, 61->14); this guard
// makes that principle a ratchet so it cannot regress.
//
// Five rules over the census produced by test/helpers/test_census.dart:
//
//   Z  zero assertions   every body in scope asserts >=1 (hard fail, {} baseline)
//   S  single assertion  per-file count of 1-assertion bodies <= baseline; a
//                        file absent from the baseline must have none
//   G  grouping          every file registers >=2 test bodies (integration_test
//                        exempt: 1 boot = 1 suite is the isolation contract)
//   E  e2e density       every integration_test suite asserts >=4 times total
//   P  playwright        every web_ui/e2e spec file asserts >=1 time (file
//                        level only: support/fixtures.ts auto-asserts page
//                        health after every test, so a body need not)
//
// The guard is itself a real guard, not a source-grep that asserts nothing: the
// self-test group below runs the parser over embedded fixture sources and fails
// loudly if the census regresses (member calls, strings, comments, reflow,
// quality-ok, nesting, TS containers, regex literals). Baselines live under
// test/baselines/ so test-integrity guards them; ratchet down with
// FPAI_TIGHTEN_BASELINES=1 (it only shrinks — new debt still fails).

import 'package:flutter_test/flutter_test.dart';

import '../helpers/source_ratchet.dart';
import '../helpers/test_census.dart';

const _zeroBaseline = 'test/baselines/test_quality_zero.json';
const _singleBaseline = 'test/baselines/test_quality_single.json';
const _groupingBaseline = 'test/baselines/test_quality_grouping.json';
const _e2eBaseline = 'test/baselines/test_quality_e2e_density.json';

// --- cached census (scanned once, lazily, on first use) -------------------

// Top-level finals are lazily initialized (the scan runs on first read, once).
final List<FileCensus> _unitCensus = [
  ...dartTestFiles('test').map(scanDartFile),
  ...vitestFiles('web_ui/src').map(scanTsFile),
];
final List<FileCensus> _integCensus = integrationTestFiles(
  'integration_test',
).map(scanDartFile).toList();
final List<String> _pwSpecs = playwrightSpecs('web_ui/e2e');

void main() {
  group('census self-test: the parser sees what it claims to see', () {
    test('counts direct assertions: zero, one, and many', () {
      final zero = scanDartSource('z.dart', _fixtureZero);
      final single = scanDartSource('s.dart', _fixtureSingle);
      final multi = scanDartSource('m.dart', _fixtureMulti);
      expect(
        zero.bodies.single.assertions,
        0,
        reason: 'a body with no expect is a Z violation',
      );
      expect(zero.zeroCount(), 1);
      expect(single.singleCount(), 1);
      expect(multi.bodies.single.assertions, 3, reason: 'three expect( sites');
      expect(multi.zeroCount() + multi.singleCount(), 0);
    });

    test('resolves an assertion made through an in-file helper', () {
      final c = scanDartSource('h.dart', _fixtureHelper);
      expect(
        c.bodies.single.assertions,
        1,
        reason: 'the expectFoo() call resolves to one assertion',
      );
      expect(
        c.zeroCount(),
        0,
        reason: 'a helper-resolved body is not a Z violation',
      );
    });

    test('ignores member calls, expect( in strings, and test( in comments', () {
      final member = scanDartSource('m.dart', _fixtureMemberCall);
      expect(
        member.bodies.length,
        1,
        reason: 'tester.test(force:) is a member call, not a second body',
      );
      final str = scanDartSource('s.dart', _fixtureExpectInString);
      expect(
        str.bodies.single.assertions,
        0,
        reason: 'expect( inside a string is blanked, not an assertion',
      );
      final com = scanDartSource('c.dart', _fixtureComment);
      expect(com.bodies.length, 1, reason: 'test( inside a comment is blanked');
      expect(com.bodies.single.assertions, 1);
    });

    test('reads a 200-column reflowed one-line test by offset', () {
      final c = scanDartSource('r.dart', _fixtureReflow);
      expect(c.bodies.length, 1);
      expect(
        c.bodies.single.assertions,
        3,
        reason: 'the whole body is one long line; offsets carry it',
      );
    });

    test('honours a quality-ok marker on the line above', () {
      final c = scanDartSource('q.dart', _fixtureQualityOk);
      expect(c.bodies.single.exempt, isTrue);
      expect(c.zeroCount(), 0, reason: 'an exempt body is skipped by rule Z');
    });

    test('finds a test nested in groups', () {
      final c = scanDartSource('g.dart', _fixtureNestedGroup);
      expect(c.bodies.length, 1, reason: 'group( is a container, not a body');
      expect(c.bodies.single.assertions, 1);
    });

    test('scans TypeScript: describe is a container, leaves are judged', () {
      final c = scanTsSource('t.ts', _fixtureTs);
      expect(c.bodies.length, 3, reason: 'describe + it + test');
      expect(c.leafCount(), 2, reason: 'describe is not a leaf');
      expect(
        c.zeroCount(),
        1,
        reason: 'the leaf test with no expect is a Z violation',
      );
    });

    test('blankTs survives a regex literal containing a backtick', () {
      final c = scanTsSource('r.ts', _fixtureTsRegex);
      expect(
        c.bodies.length,
        1,
        reason: 'the backtick inside /["{`]+/ must not open a phantom template',
      );
      expect(c.bodies.single.assertions, 1);
    });
  });

  group('rule Z: no test body registers zero assertions', () {
    test('every body in scope asserts at least once (hard fail)', () {
      final census = <String, List<RatchetHit>>{};
      for (final c in [..._unitCensus, ..._integCensus]) {
        final hits = <RatchetHit>[
          for (final b in c.bodies.where(
            (b) => b.isLeaf && !b.exempt && b.assertions == 0,
          ))
            RatchetHit(
              c.path,
              b.line,
              b.line,
              0,
              b.description,
              '0 assertions',
            ),
        ];
        if (hits.isNotEmpty) census[c.path] = hits;
      }
      final baseline = readBaseline(_zeroBaseline);
      final problems = ratchetProblems(
        baseline: baseline,
        census: census,
        baselinePath: _zeroBaseline,
        noun: 'zero-assertion test bodies',
        advice: (h) =>
            'add a real assertion the body warrants, or // quality-ok: <reason> if it is deliberately live/env-gated',
        fix:
            'Rule Z has no ratchet: the baseline is {} and stays {}. Fix the body or mark it quality-ok.',
      );
      expect(
        problems,
        isEmpty,
        reason: _format(
          problems,
          'Rule Z: ${_zeroCount(census)} zero-assertion bodies in ${census.length} files',
        ),
      );
      expect(
        _unitCensus.length + _integCensus.length,
        greaterThan(500),
        reason: 'the census must scan the real tree, not an empty one',
      );
    });
  });

  group('rule S: single-assertion bodies ratchet down only', () {
    test('per-file count never grows past the baseline', () {
      final census = <String, List<RatchetHit>>{};
      for (final c in [..._unitCensus, ..._integCensus]) {
        final hits = <RatchetHit>[
          for (final b in c.bodies.where(
            (b) => b.isLeaf && !b.exempt && b.assertions == 1,
          ))
            RatchetHit(c.path, b.line, b.line, 0, b.description, '1 assertion'),
        ];
        if (hits.isNotEmpty) census[c.path] = hits;
      }
      final baseline = readBaseline(_singleBaseline);
      tightenBaselineIfAsked(_singleBaseline, baseline, census);
      final problems = ratchetProblems(
        baseline: baseline,
        census: census,
        baselinePath: _singleBaseline,
        noun: 'single-assertion test bodies',
        advice: (h) =>
            'fold this body into a sibling test (#788-style) or add the assertion it implies',
        fix:
            'A file absent from the baseline must have none. Move debt down with FPAI_TIGHTEN_BASELINES=1 (it only shrinks).',
      );
      expect(
        problems,
        isEmpty,
        reason: _format(
          problems,
          'Rule S: ${_hitCount(census)} single-assertion bodies in ${census.length} files; baseline allows ${_baselineTotal(baseline)}',
        ),
      );
      expect(
        _unitCensus.length,
        greaterThan(500),
        reason: 'the census must scan the real tree',
      );
    });
  });

  group('rule G: every file registers at least two test bodies', () {
    test('integration_test is exempt; everything else groups', () {
      final census = <String, List<RatchetHit>>{};
      for (final c in _unitCensus) {
        if (c.leafCount() < 2) {
          census[c.path] = [
            RatchetHit(
              c.path,
              1,
              1,
              0,
              'grouping',
              'registers ${c.leafCount()} test bodies; needs >= 2',
            ),
          ];
        }
      }
      final baseline = readBaseline(_groupingBaseline);
      tightenBaselineIfAsked(_groupingBaseline, baseline, census);
      final problems = ratchetProblems(
        baseline: baseline,
        census: census,
        baselinePath: _groupingBaseline,
        noun: 'ungrouped files',
        advice: (h) =>
            'register a second test body in this file, or merge it into a sibling suite',
        fix:
            'integration_test is exempt (1 boot = 1 suite is the documented isolation contract). A new ungrouped file fails.',
      );
      expect(
        problems,
        isEmpty,
        reason: _format(
          problems,
          'Rule G: ${census.length} files register <2 test bodies; baseline lists ${baseline.length}',
        ),
      );
      expect(
        _unitCensus.length,
        greaterThan(500),
        reason: 'the census must scan the real tree',
      );
    });
  });

  group('rule E: every integration suite asserts at least four times', () {
    test('thin suites ratchet down; browser_test is baselined', () {
      final census = <String, List<RatchetHit>>{};
      for (final c in _integCensus) {
        if (c.totalAssertions < 4) {
          census[c.path] = [
            RatchetHit(
              c.path,
              1,
              1,
              0,
              'e2e density',
              '${c.totalAssertions} assertions; needs >= 4',
            ),
          ];
        }
      }
      final baseline = readBaseline(_e2eBaseline);
      tightenBaselineIfAsked(_e2eBaseline, baseline, census);
      final problems = ratchetProblems(
        baseline: baseline,
        census: census,
        baselinePath: _e2eBaseline,
        noun: 'thin e2e suites',
        advice: (h) => 'add the assertions the suite journey warrants',
        fix:
            'browser_test.dart drives Playwright; its real assertions live in web_ui/e2e/. A new thin suite fails.',
      );
      expect(
        problems,
        isEmpty,
        reason: _format(
          problems,
          'Rule E: ${census.length} thin suites; baseline lists ${baseline.length}',
        ),
      );
      expect(
        _integCensus.length,
        greaterThan(20),
        reason: 'the census must scan the real tree',
      );
    });
  });

  group('rule P: every playwright spec asserts at least once', () {
    test('file level only — fixtures.ts auto-asserts page health', () {
      final census = <String, List<RatchetHit>>{};
      for (final p in _pwSpecs) {
        if (countPlaywrightExpects(p) == 0) {
          census[p] = [
            RatchetHit(
              p,
              1,
              1,
              0,
              'playwright',
              '0 explicit expect( in the spec file',
            ),
          ];
        }
      }
      // No baseline: a spec body need not assert (support/fixtures.ts asserts
      // page health after every test), but the FILE must assert at least once.
      final problems = <String>[
        for (final e in census.entries)
          '${e.key} has no explicit expect( anywhere in the spec file',
      ];
      expect(
        problems,
        isEmpty,
        reason: _format(
          problems,
          'Rule P: ${census.length} of ${_pwSpecs.length} specs have no expect(',
        ),
      );
      expect(
        _pwSpecs.length,
        greaterThan(0),
        reason: 'the census must find the playwright specs',
      );
    });
  });
}

// --- failure formatting ---------------------------------------------------

/// Joins [problems], caps the detail at ~40 lines, then appends [totals] and
/// the tighten hint. Only ever shown on failure.
String _format(List<String> problems, String totals) {
  const cap = 40;
  final out = <String>[];
  var lines = 0;
  outer:
  for (final p in problems) {
    for (final line in p.split('\n')) {
      if (lines >= cap) {
        out.add('  ... truncated at $cap lines');
        break outer;
      }
      out.add(line);
      lines++;
    }
  }
  out
    ..add(totals)
    ..add(
      'Set FPAI_TIGHTEN_BASELINES=1 to ratchet the baselines down to this census (only shrinks; new debt still fails).',
    );
  return out.join('\n');
}

int _hitCount(Map<String, List<RatchetHit>> census) =>
    census.values.fold(0, (a, hits) => a + hits.length);

int _zeroCount(Map<String, List<RatchetHit>> census) => _hitCount(census);

int _baselineTotal(Map<String, int> baseline) =>
    baseline.values.fold(0, (a, b) => a + b);

// --- self-test fixtures ---------------------------------------------------
// Raw triple-quoted so `$`, quotes and backticks stay literal. The census
// blanks these strings when it scans THIS file, so none of them register as
// bodies here; they exist only to be parsed by scanDartSource/scanTsSource.

const _fixtureZero = r'''
void main() {
  test('zero assertions', () {
    print('nothing checked');
  });
}
''';

const _fixtureSingle = r'''
void main() {
  test('one assertion', () {
    expect(1, 1);
  });
}
''';

const _fixtureMulti = r'''
void main() {
  test('many assertions', () {
    expect(1, 1);
    expect(2, 2);
    expect(3, 3);
  });
}
''';

const _fixtureHelper = r'''
void expectFoo() {
  expect(foo, isNotNull);
}
void main() {
  test('asserts via helper', () {
    expectFoo();
  });
}
''';

const _fixtureMemberCall = r'''
void main() {
  test('member call is not a body', () {
    tester.test(force: true);
    expect(1, 1);
  });
}
''';

const _fixtureExpectInString = r'''
void main() {
  test('string with expect', () {
    final s = 'expect(1, 1) is not an assertion';
    print(s);
  });
}
''';

const _fixtureComment = r'''
void main() {
  // test('commented out', () { expect(1,1); });
  test('real', () {
    expect(1, 1);
  });
}
''';

const _fixtureReflow = r'''
void main() {
  test('a 200-column reflowed test that packs many assertions onto one very long line so the body must be found by offset rather than by line', () { expect(1, 1); expect(2, 2); expect(3, 3); });
}
''';

const _fixtureQualityOk = r'''
void main() {
  // quality-ok: deliberate live-gated body
  test('exempt', () {
    print('no assertions');
  });
}
''';

const _fixtureNestedGroup = r'''
void main() {
  group('outer', () {
    group('inner', () {
      test('nested', () {
        expect(1, 1);
      });
    });
  });
}
''';

const _fixtureTs = r'''
import { test, expect, describe } from 'vitest';
describe('suite', () => {
  it('asserts', () => {
    expect(1).toBe(1);
  });
  test('zero', () => {
    console.log('nothing');
  });
});
''';

const _fixtureTsRegex = r'''
import { it, expect } from 'vitest';
it('regex with a backtick', () => {
  const re = /["{`]+([^"`}$]+)/g;
  expect(re.test('x')).toBe(true);
});
''';
