// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The test-quality census: the parser behind test/quality/test_quality_census_test.dart.
// It finds every registered test body in a Dart or TypeScript source file and
// counts the assertions each body makes, so the guard can enforce the #788
// principle — no test that asserts nothing, no file that registers a single
// lonely test.
//
// Built on dart_source.dart's single-pass string/comment blanking, so an
// `expect(` inside a string or a comment never counts, and the mandatory
// lookbehind below keeps `tester.test(force: true)` member calls from
// registering as test bodies.
//
// This is deliberately NOT a *_test.dart file: CI must never run it as a
// suite. It is a helper library.

import 'dart:io';
import 'dart:typed_data';

import 'dart_source.dart';

/// One registered test body and what it asserts.
class CensusBody {
  const CensusBody({
    required this.kind,
    required this.line,
    required this.description,
    required this.assertions,
    required this.exempt,
  });

  /// `test`, `testWidgets`, `it` or `describe`.
  final String kind;

  /// 1-based line of the declaration (`test(` / `testWidgets(` / `it(` / `describe(`).
  final int line;

  /// The first string argument, trimmed, for failure messages.
  final String description;

  /// Direct + helper-resolved assertion sites inside the body.
  final int assertions;

  /// `// quality-ok: <reason>` on the declaration line or the line above.
  final bool exempt;

  /// A `describe` is a container, not a test; the rules judge leaves only.
  bool get isLeaf => kind != 'describe';
}

/// Every test body registered in one file, plus the file-level totals the
/// grouping and density rules read.
class FileCensus {
  FileCensus(this.path, this.bodies);

  final String path;
  final List<CensusBody> bodies;

  /// Assertions across the file's non-exempt bodies (what rule E sums).
  int get totalAssertions =>
      bodies.where((b) => !b.exempt).fold(0, (sum, b) => sum + b.assertions);

  /// Leaf bodies that register no assertion at all (rule Z violations).
  int zeroCount() =>
      bodies.where((b) => b.isLeaf && !b.exempt && b.assertions == 0).length;

  /// Leaf bodies that register exactly one assertion (rule S debt).
  int singleCount() =>
      bodies.where((b) => b.isLeaf && !b.exempt && b.assertions == 1).length;

  /// Leaf bodies the file registers (rule G floor: at least 2).
  int leafCount() => bodies.where((b) => b.isLeaf).length;
}

// --- patterns -------------------------------------------------------------

/// A test declaration. The lookbehind is load-bearing: a member call like
/// `tester.test(force: true)` must NOT register as a body.
final RegExp _dartTestDecl = RegExp(r'(?<![.\w$])(test|testWidgets)\s*\(');
final RegExp _tsTestDecl = RegExp(r'(?<![.\w$])(test|it|describe)\s*\(');

/// A direct assertion site. `expectLater`/`verifyNever` are ordered before
/// their prefixes so the alternation cannot stop at the shorter name. `fail`
/// counts inside a test body (a body that calls it is asserting).
final RegExp _dartAssert = RegExp(
  r'\b(expect|expectLater|verify|verifyNever|matchesGoldenFile|fail)\s*\(',
);

/// A real matcher. Used to decide whether a FUNCTION is an assertion helper:
/// a body whose only "assertion" is a bare `fail(...)` is an invariant guard
/// (e.g. `_repoRoot()` failing when the checkout is missing), not a helper
/// whose call should count as an assertion.
final RegExp _dartHelperAssert = RegExp(
  r'\b(expect|expectLater|verify|verifyNever|matchesGoldenFile)\s*\(',
);
final RegExp _tsAssert = RegExp(r'\b(expect|assert|toThrow)\s*\(');

/// The exemption marker, in the same shape as `theme-keep:` / `io-ok:`.
final RegExp _qualityOk = RegExp(r'(//|/\*|\*)\s*quality-ok\s*:');

// --- Dart -----------------------------------------------------------------

/// Read and scan a Dart file from disk.
FileCensus scanDartFile(String path) =>
    scanDartSource(path, File(path).readAsStringSync());

/// Scan Dart [source] (labelled [path] for reports). Exposed so the guard's
/// self-test can run the real parser over embedded fixture strings.
FileCensus scanDartSource(String path, String source) {
  final src = DartSource(path, source);
  final code = src.code;
  // DartSource._functions() misreads `=> name(...)` arrow-call targets as
  // declarations (the `>` prefix looks like a generic return type such as
  // `Future<T>`). Those phantoms would pollute the helper set and make
  // _declaredInside skip a real helper call, so drop them: a genuine
  // declaration is preceded by a return type, never by `=>`.
  final functions = src.functions
      .where((f) => !_isArrowCallTarget(code, f.nameOffset))
      .toList();
  final lineStarts = _lineStarts(source);
  final helpers = _assertingHelpers(src, functions);
  final bodies = <CensusBody>[];
  for (final m in _dartTestDecl.allMatches(code)) {
    final close = _matchParen(code, m.end - 1);
    if (close < 0) continue; // unbalanced; not a real body
    final bodyStart = m.start;
    final bodyEnd = close + 1;
    final body = code.substring(bodyStart, bodyEnd);
    var assertions = _dartAssert.allMatches(body).length;
    assertions += _helperCallCount(
      functions,
      body,
      bodyStart,
      bodyEnd,
      helpers,
    );
    final declLine0 = src.lineOf(m.start);
    bodies.add(
      CensusBody(
        kind: m[1]!,
        line: declLine0 + 1,
        description: _descriptionAt(source, m.end),
        assertions: assertions,
        exempt: _isExempt(source, lineStarts, declLine0),
      ),
    );
  }
  return FileCensus(path, bodies);
}

/// True when the function name at [nameOffset] is the target of an arrow
/// (`=> name(`), i.e. a call DartSource misread as a declaration.
bool _isArrowCallTarget(String code, int nameOffset) {
  var i = nameOffset - 1;
  while (i >= 0) {
    final c = code.codeUnitAt(i);
    if (c == 32 || c == 10 || c == 9 || c == 13) {
      i--;
      continue;
    }
    break;
  }
  return i >= 1 &&
      code.codeUnitAt(i) == 62 &&
      code.codeUnitAt(i - 1) == 61; // =>
}

/// Function names in [src] whose bodies assert — directly, or (fixed point,
/// depth <= 3) by calling another such function. A call to one of these from
/// a test body counts as an assertion: this is what clears
/// `expectActiveTipAfterOwnsClock()`, `check(...)` and friends.
///
/// A function whose body registers test bodies (`main`, or any test-runner
/// wrapper) is a CONTAINER, never a helper: its "assertions" belong to the
/// test bodies inside it, not to itself. Without this exclusion `main` lands
/// in the set and the integration suites' `app.main(const [])` boot call is
/// miscounted as an assertion.
Set<String> _assertingHelpers(DartSource src, List<DartFunction> functions) {
  final code = src.code;
  final containers = <String>{};
  for (final f in functions) {
    final b = f.body;
    if (b == null) continue;
    if (_dartTestDecl.hasMatch(code.substring(b.start, b.end))) {
      containers.add(f.name);
    }
  }
  final helpers = <String>{};
  for (final f in functions) {
    if (containers.contains(f.name)) continue;
    final b = f.body;
    if (b == null) continue;
    if (_dartHelperAssert.hasMatch(code.substring(b.start, b.end))) {
      helpers.add(f.name);
    }
  }
  // Two propagation passes on top of the direct layer = depth 3.
  for (var pass = 0; pass < 2; pass++) {
    final added = <String>{};
    for (final f in functions) {
      if (containers.contains(f.name) || helpers.contains(f.name)) continue;
      final b = f.body;
      if (b == null) continue;
      final body = code.substring(b.start, b.end);
      for (final name in helpers) {
        if (!body.contains(name)) continue;
        if (RegExp(r'\b' + RegExp.escape(name) + r'\s*\(').hasMatch(body)) {
          added.add(f.name);
          break;
        }
      }
    }
    if (added.isEmpty) break;
    helpers.addAll(added);
  }
  return helpers;
}

/// Count calls to asserting helpers inside a test body. A helper declared
/// INSIDE the body is skipped: its own `expect(` is already counted by the
/// direct layer (the body range includes the nested declaration), so counting
/// the call too would double-count.
int _helperCallCount(
  List<DartFunction> functions,
  String body,
  int bodyStart,
  int bodyEnd,
  Set<String> helpers,
) {
  if (helpers.isEmpty) return 0;
  var count = 0;
  for (final name in helpers) {
    if (_declaredInside(functions, bodyStart, bodyEnd, name)) continue;
    final re = RegExp(r'\b' + RegExp.escape(name) + r'\s*\(');
    count += re.allMatches(body).length;
  }
  return count;
}

bool _declaredInside(
  List<DartFunction> functions,
  int bodyStart,
  int bodyEnd,
  String name,
) {
  for (final f in functions) {
    if (f.name == name && f.nameOffset >= bodyStart && f.nameOffset < bodyEnd) {
      return true;
    }
  }
  return false;
}

// --- TypeScript -----------------------------------------------------------

/// Read and scan a vitest spec from disk.
FileCensus scanTsFile(String path) =>
    scanTsSource(path, File(path).readAsStringSync());

/// Scan TypeScript [source] (labelled [path] for reports). The TS side has no
/// helper layer (vitest specs assert inline); `describe` bodies are found but
/// marked non-leaf so the rules judge only `test`/`it`.
FileCensus scanTsSource(String path, String source) {
  final code = blankTs(source);
  final lineStarts = _lineStarts(source);
  final bodies = <CensusBody>[];
  for (final m in _tsTestDecl.allMatches(code)) {
    final close = _matchParen(code, m.end - 1);
    if (close < 0) continue;
    final body = code.substring(m.start, close + 1);
    final declLine0 = _lineOf(lineStarts, m.start);
    bodies.add(
      CensusBody(
        kind: m[1]!,
        line: declLine0 + 1,
        description: _descriptionAt(source, m.end),
        assertions: _tsAssert.allMatches(body).length,
        exempt: _isExempt(source, lineStarts, declLine0),
      ),
    );
  }
  return FileCensus(path, bodies);
}

/// Blank TS/JS strings, template literals (keeping `${...}` interpolation as
/// code), line comments and block comments in one pass. Returns a same-length
/// string with blanks (spaces; newlines preserved) so offsets survive.
String blankTs(String source) {
  final out = Uint16List.fromList(source.codeUnits);
  final n = source.length;
  int at(int i) => i >= 0 && i < n ? source.codeUnitAt(i) : -1;
  void blank(int i) {
    if (i >= 0 && i < n && out[i] != 10) out[i] = 32;
  }

  // Frame stack. mode: 's' = '..." string, 't' = `template`, 'i' = template
  // interpolation (code; tracks its own brace depth).
  final stack = <_TsFrame>[];
  var i = 0;
  while (i < n) {
    final c = source.codeUnitAt(i);
    final top = stack.isEmpty ? null : stack.last;
    final inCode = top == null || top.mode == 'i';

    if (inCode) {
      if (top != null && top.mode == 'i') {
        if (c == 123) {
          top.depth++;
          i++;
          continue;
        }
        if (c == 125 && --top.depth == 0) {
          stack.removeLast();
          i++;
          continue;
        }
      }
      if (c == 47) {
        if (at(i + 1) == 47) {
          // line comment
          var end = source.indexOf('\n', i);
          if (end < 0) end = n;
          for (var j = i; j < end; j++) {
            blank(j);
          }
          i = end;
          continue;
        }
        if (at(i + 1) == 42) {
          // block comment
          final found = source.indexOf('*/', i + 2);
          final end = found < 0 ? n : found + 2;
          for (var j = i; j < end; j++) {
            blank(j);
          }
          i = end;
          continue;
        }
        // Regex literal? A `/` after an operand (`)`, `]`, `}`, identifier,
        // number) is division; anywhere else it opens a regex. Regexes matter:
        // one containing a quote or backtick (`/["{`]+/`) would otherwise leak
        // string/template state and blank the rest of the file.
        if (_regexAt(out, i, n)) {
          var j = i + 1;
          var inClass = false;
          while (j < n && source.codeUnitAt(j) != 10) {
            final cj = source.codeUnitAt(j);
            if (cj == 92) {
              j += 2;
              continue;
            }
            if (cj == 91) {
              inClass = true;
            } else if (cj == 93) {
              inClass = false;
            } else if (cj == 47 && !inClass) {
              break;
            }
            j++;
          }
          if (j < n && source.codeUnitAt(j) == 47) {
            for (var b = i; b <= j; b++) {
              blank(b);
            }
            i = j + 1;
            continue;
          }
        }
      }
      if (c == 39 || c == 34) {
        stack.add(_TsFrame('s', quote: c));
        blank(i);
        i++;
        continue;
      }
      if (c == 96) {
        stack.add(_TsFrame('t'));
        blank(i);
        i++;
        continue;
      }
      i++;
      continue;
    }

    if (top.mode == 's') {
      if (c == 92) {
        blank(i);
        blank(i + 1);
        i += 2;
        continue;
      }
      if (c == top.quote) {
        blank(i);
        stack.removeLast();
        i++;
        continue;
      }
      blank(i);
      i++;
      continue;
    }

    // template literal
    if (c == 92) {
      blank(i);
      blank(i + 1);
      i += 2;
      continue;
    }
    if (c == 36 && at(i + 1) == 123) {
      // ${ -> interpolation, code
      blank(i);
      blank(i + 1);
      stack.add(_TsFrame('i', depth: 1));
      i += 2;
      continue;
    }
    if (c == 96) {
      blank(i);
      stack.removeLast();
      i++;
      continue;
    }
    blank(i);
    i++;
  }
  return String.fromCharCodes(out);
}

class _TsFrame {
  _TsFrame(this.mode, {this.depth = 0, this.quote = 0});
  final String mode; // 's' | 't' | 'i'
  int depth;
  final int quote;
}

/// True when the `/` at [i] opens a regex literal: the previous non-blank
/// character in the already-blanked code is an operator/punctuation (or there
/// is none), not an operand that would make it division.
bool _regexAt(Uint16List out, int i, int n) {
  var k = i - 1;
  while (k >= 0) {
    final c = out[k];
    if (c == 32 || c == 10 || c == 9 || c == 13) {
      k--;
      continue;
    }
    // Operand -> division. Everything else -> regex.
    return !(c == 41 ||
        c == 93 ||
        c == 125 ||
        c == 95 ||
        c == 36 ||
        (c >= 48 && c <= 57) ||
        (c >= 65 && c <= 90) ||
        (c >= 97 && c <= 122));
  }
  return true; // start of file
}

/// Count explicit `expect(` calls in a Playwright spec file (rule P is
/// file-level only: support/fixtures.ts auto-asserts page health after every
/// test, so a spec body need not assert, but the file must assert once).
int countPlaywrightExpects(String path) {
  final code = blankTs(File(path).readAsStringSync());
  return RegExp(r'\bexpect\s*\(').allMatches(code).length;
}

// --- shared helpers -------------------------------------------------------

/// Index of the `)` that closes the `(` at [open], by bracket counting over
/// already-blanked code (so strings/comments cannot unbalance it).
int _matchParen(String code, int open) {
  var depth = 0;
  for (var i = open; i < code.length; i++) {
    final c = code.codeUnitAt(i);
    if (c == 40) {
      depth++;
    } else if (c == 41 && --depth == 0) {
      return i;
    }
  }
  return -1;
}

List<int> _lineStarts(String source) {
  final starts = <int>[0];
  for (var i = 0; i < source.length; i++) {
    if (source.codeUnitAt(i) == 10) starts.add(i + 1);
  }
  return starts;
}

int _lineOf(List<int> starts, int offset) {
  var lo = 0, hi = starts.length - 1;
  while (lo < hi) {
    final mid = (lo + hi + 1) >> 1;
    if (starts[mid] <= offset) {
      lo = mid;
    } else {
      hi = mid - 1;
    }
  }
  return lo;
}

String _lineText(List<int> starts, String source, int line) {
  if (line < 0 || line >= starts.length) return '';
  final end = line + 1 < starts.length ? starts[line + 1] - 1 : source.length;
  return source.substring(starts[line], end);
}

/// A body is exempt when `// quality-ok: <reason>` sits on its declaration
/// line or the line directly above.
bool _isExempt(String source, List<int> lineStarts, int declLine0) {
  for (final l in [declLine0, declLine0 - 1]) {
    if (l < 0) continue;
    if (_qualityOk.hasMatch(_lineText(lineStarts, source, l))) return true;
  }
  return false;
}

/// The first string argument after the declaration's `(`, for reports.
String _descriptionAt(String source, int afterOpen) {
  final n = source.length;
  var i = afterOpen;
  while (i < n &&
      (source.codeUnitAt(i) == 32 ||
          source.codeUnitAt(i) == 9 ||
          source.codeUnitAt(i) == 10 ||
          source.codeUnitAt(i) == 13)) {
    i++;
  }
  if (i >= n) return '';
  final q = source.codeUnitAt(i);
  if (q != 39 && q != 34 && q != 96) return '';
  final triple =
      i + 2 < n &&
      source.codeUnitAt(i + 1) == q &&
      source.codeUnitAt(i + 2) == q;
  final sb = StringBuffer();
  for (var j = i + (triple ? 3 : 1); j < n; j++) {
    final c = source.codeUnitAt(j);
    if (c == 92) {
      j++;
      continue;
    }
    if (c == q &&
        (!triple ||
            (j + 2 < n &&
                source.codeUnitAt(j + 1) == q &&
                source.codeUnitAt(j + 2) == q))) {
      break;
    }
    if (c == 10 || c == 13) {
      sb.write(' ');
    } else {
      sb.write(String.fromCharCode(c));
    }
  }
  final text = sb.toString().trim();
  return text.length > 90 ? '${text.substring(0, 87)}...' : text;
}

// --- file enumeration -----------------------------------------------------

List<String> _filesUnder(String root, bool Function(String path) keep) {
  final dir = Directory(root);
  if (!dir.existsSync()) return [];
  return dir
      .listSync(recursive: true)
      .whereType<File>()
      .map((f) => f.path.replaceAll('\\', '/'))
      .where(keep)
      .toList()
    ..sort();
}

/// Dart unit/widget test files under `test/` (the guard's own file included).
List<String> dartTestFiles(String root) =>
    _filesUnder(root, (p) => p.endsWith('_test.dart'));

/// Dart integration suites under `integration_test/`.
List<String> integrationTestFiles(String root) =>
    _filesUnder(root, (p) => p.endsWith('_test.dart'));

/// Vitest specs under `web_ui/src/`.
List<String> vitestFiles(String root) =>
    _filesUnder(root, (p) => p.endsWith('.test.ts') || p.endsWith('.test.tsx'));

/// Playwright specs under `web_ui/e2e/`.
List<String> playwrightSpecs(String root) =>
    _filesUnder(root, (p) => p.endsWith('.spec.ts'));
