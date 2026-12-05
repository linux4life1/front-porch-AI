// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Unit tests for fixDynamicMacroBraces — the single→double brace repair that
// makes a weak local model's {pick}/{roll} attempts actually resolve as macros
// in generated lorebook entries and greetings, without mangling real prose.

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/services/chargen/char_macro.dart';

void main() {
  group('fixDynamicMacroBraces', () {
    test('a macro attempt is doubled, and prose that is not one is left alone', () {
      // The four macro names, plus the roll arg syntaxes the parser accepts.
      expect(fixDynamicMacroBraces('today: {pick:stew, pie, wine}'), 'today: {{pick:stew, pie, wine}}');
      expect(fixDynamicMacroBraces('{roll:d20}'), '{{roll:d20}}');
      expect(fixDynamicMacroBraces('{random:a,b}'), '{{random:a,b}}');
      expect(fixDynamicMacroBraces('{dice:2d6}'), '{{dice:2d6}}');
      expect(fixDynamicMacroBraces('{roll::1d20+5}'), '{{roll::1d20+5}}');
      expect(fixDynamicMacroBraces('{roll d6}'), '{{roll d6}}');

      // The name is lowercased on the way through.
      expect(fixDynamicMacroBraces('{Pick:A, B}'), '{{pick:A, B}}');
      expect(fixDynamicMacroBraces('{ROLL:d4}'), '{{roll:d4}}');

      // Several in one string.
      expect(fixDynamicMacroBraces('{pick:a,b} then {roll:d6} guards'), '{{pick:a,b}} then {{roll:d6}} guards');

      // Already doubled: no triple braces.
      const doubled = 'board reads {{pick:stew, pie}}';
      expect(fixDynamicMacroBraces(doubled), doubled);
      // The built-in macros are never touched.
      const builtIn = 'Hello {{user}}, I am {{char}}. {{time}} now.';
      expect(fixDynamicMacroBraces(builtIn), builtIn);

      // Genuine single braces in prose stay single.
      const prose = 'She whispered {softly} and left a {note} on the desk.';
      expect(fixDynamicMacroBraces(prose), prose);

      // Malformed braces stay as they are rather than being "fixed" into
      // something wrong: 2-open/1-close and 1-open/2-close both pass through.
      expect(fixDynamicMacroBraces('{{pick:a,b}'), '{{pick:a,b}');
      expect(fixDynamicMacroBraces('{pick:a,b}}'), '{pick:a,b}}');

      expect(fixDynamicMacroBraces(''), '');
      expect(fixDynamicMacroBraces('plain world lore text'), 'plain world lore text');
    });
  });
}