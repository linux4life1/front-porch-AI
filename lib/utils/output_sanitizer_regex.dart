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

import 'package:front_porch_ai/models/models.dart';

const _maskRegex = <String, String>{
  'a': r'[^\x00-\x1F\x7F-\x9F]', // any printable
  'w': r'[a-zA-Z0-9]', // alphanumeric
  'd': r'[0-9]', // digit
  'l': r'[a-zA-Z]', // letter
  'p': r'[^a-zA-Z0-9\x00-\x1F\x7F-\x9F]', // punctuation / symbol / space
};

const _regexMetaChars = r'.()+*?[]{}^$|';

bool _needsEscape(String ch) => _regexMetaChars.contains(ch) || ch == r'\';

String compileFindPattern(String input) {
  final out = StringBuffer();
  var i = 0;
  while (i < input.length) {
    final ch = input[i];
    if (ch == r'\') {
      if (i + 1 >= input.length) {
        throw const FormatException('Trailing backslash');
      }
      final next = input[i + 1];
      if (next == r'\') {
        out.write(r'\\');
        i += 2;
      } else if (next == '(') {
        var depth = 1;
        var j = i + 2;
        while (j < input.length && depth > 0) {
          if (input[j] == r'\') {
            j += 2; // skip escaped character
          } else if (input[j] == '(') {
            depth++;
            j++;
          } else if (input[j] == ')') {
            depth--;
            if (depth > 0) j++;
          } else {
            j++;
          }
        }
        if (depth != 0) {
          throw const FormatException('Unclosed capture group \\(');
        }
        out.write('(');
        out.write(input.substring(i + 2, j));
        out.write(')');
        i = j + 1;
        i = _consumeQuantifier(input, i, out);
      } else {
        final regex = _maskRegex[next];
        if (regex == null) {
          throw FormatException('Unknown mask: \\$next');
        }
        out.write(regex);
        i += 2;
        i = _consumeQuantifier(input, i, out);
      }
    } else {
      if (_needsEscape(ch)) {
        out.write(r'\');
      }
      out.write(ch);
      i++;
    }
  }
  return out.toString();
}

int _consumeQuantifier(String input, int pos, StringBuffer out) {
  if (pos >= input.length) return pos;
  final ch = input[pos];
  if (ch == '?' || ch == '+' || ch == '*') {
    out.write(ch);
    return pos + 1;
  }
  if (ch == '{') {
    final close = input.indexOf('}', pos);
    if (close == -1) {
      throw const FormatException('Unclosed quantifier {');
    }
    final inner = input.substring(pos + 1, close);
    if (!_isValidQuantifier(inner)) {
      throw FormatException('Invalid quantifier: {$inner}');
    }
    out.write(input.substring(pos, close + 1));
    return close + 1;
  }
  return pos;
}

bool _isValidQuantifier(String inner) {
  if (inner.isEmpty) return false;
  final parts = inner.split(',');
  if (parts.length > 2) return false;
  for (final p in parts) {
    if (p.isEmpty) continue; // allows trailing comma for {n,}
    if (!RegExp(r'^\d+$').hasMatch(p)) return false;
  }
  return true;
}

String compileReplacePattern(String input) {
  const placeholder = '\x00DOLLAR\x00';
  var result = input.replaceAll(r'$$', placeholder);
  result = result.replaceAllMapped(RegExp(r'\\(\d+)'), (m) => '\$${m[1]}');
  result = result.replaceAll(r'\\', r'\');
  result = result.replaceAll(placeholder, r'$');
  return result;
}

bool isValidFindPattern(String input) {
  try {
    RegExp(compileFindPattern(input), caseSensitive: false);
    return true;
  } on FormatException {
    return false;
  }
}

bool hasNestedQuantifierInGroup(String input) {
  var i = 0;
  while (i < input.length) {
    if (input[i] == r'\') {
      if (i + 1 >= input.length) return false;
      final next = input[i + 1];
      if (next == '(') {
        var depth = 1;
        var j = i + 2;
        while (j < input.length && depth > 0) {
          if (input[j] == r'\') {
            j += 2;
          } else if (input[j] == '(') {
            depth++;
            j++;
          } else if (input[j] == ')') {
            depth--;
            if (depth > 0) j++;
          } else {
            j++;
          }
        }
        if (depth != 0) return false; // malformed — let compileFindPattern throw
        final groupContent = input.substring(i + 2, j);
        final afterGroup = j + 1;
        final groupQuantified = afterGroup < input.length && _isQuantifierChar(input[afterGroup]);
        if (groupQuantified && _hasInnerQuantifier(groupContent)) {
          return true;
        }
        if (_rawHasNestedQuantifiedGroup(groupContent)) {
          return true;
        }
        i = afterGroup + (groupQuantified ? 1 : 0);
      } else {
        i += 2;
      }
    } else {
      i++;
    }
  }
  return false;
}

bool _isQuantifierChar(String ch) => ch == '?' || ch == '+' || ch == '*' || ch == '{';

bool _rawHasNestedQuantifiedGroup(String s) {
  final enclosing = <bool>[];
  var hasQuantified = false; // quantified element seen at the current depth
  var i = 0;
  while (i < s.length) {
    final ch = s[i];
    if (ch == r'\') {
      i += 2;
    } else if (ch == '(') {
      enclosing.add(hasQuantified);
      hasQuantified = false;
      i++;
    } else if (ch == ')') {
      final innerQuantified = hasQuantified;
      hasQuantified = enclosing.isEmpty ? false : enclosing.removeLast();
      final groupQuantified = i + 1 < s.length && _isQuantifierChar(s[i + 1]);
      if (groupQuantified && innerQuantified) return true;
      if (groupQuantified || innerQuantified) hasQuantified = true;
      i += groupQuantified ? 2 : 1;
    } else {
      if (_isQuantifierChar(ch)) hasQuantified = true;
      i++;
    }
  }
  return false;
}

bool _hasInnerQuantifier(String content) {
  var i = 0;
  while (i < content.length) {
    final ch = content[i];
    if (ch == r'\') {
      i += 2;
    } else if (_isQuantifierChar(ch)) {
      return true;
    } else {
      i++;
    }
  }
  return false;
}

({RegExp regex, String replacement})? tryCompileRule(String find, String replace) {
  try {
    final pattern = compileFindPattern(find);
    final compiledReplace = compileReplacePattern(replace);
    return (regex: RegExp(pattern, caseSensitive: false), replacement: compiledReplace);
  } on FormatException {
    return null;
  }
}

typedef CompiledSanitizerRule = ({RegExp regex, String replacement, bool stopAfterMatch});

List<CompiledSanitizerRule> compileSanitizerRules(List<OutputSanitizerRule> rules) {
  final compiled = <CompiledSanitizerRule>[];
  for (final rule in rules) {
    if (rule.find.isEmpty) continue;
    final c = tryCompileRule(rule.find, rule.replace);
    if (c == null) continue;
    compiled.add((regex: c.regex, replacement: c.replacement, stopAfterMatch: rule.stopAfterMatch));
  }
  return compiled;
}

String sanitizeOutputCompiled(String text, List<CompiledSanitizerRule> compiled) {
  var result = text;
  for (final rule in compiled) {
    final before = result;
    result = result.replaceAllMapped(rule.regex, (m) {
      var out = rule.replacement;
      for (var i = m.groupCount; i >= 1; i--) {
        out = out.replaceAll('\$$i', m.group(i) ?? '');
      }
      return out;
    });
    if (rule.stopAfterMatch && result != before) break;
  }
  return result;
}

String sanitizeOutput(String text, List<OutputSanitizerRule> rules) =>
    sanitizeOutputCompiled(text, compileSanitizerRules(rules));
