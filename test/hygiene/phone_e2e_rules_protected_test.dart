// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const rules = ['web_ui/e2e/playwright.config.ts', 'web_ui/e2e/support/fixtures.ts'];

  String isProtected() {
    final text = File('.github/workflows/test-integrity.yml').readAsStringSync();
    final start = text.indexOf('const isProtected = (p) =>');
    expect(start, isNot(-1), reason: 'isProtected is where it was');
    return text.substring(start, text.indexOf(';\n', start));
  }

  for (final file in rules) {
    test('$file is protected as test evidence', () {
      expect(File(file).existsSync(), isTrue, reason: 'the workflow names this exact path; a move needs both');
      expect(isProtected(), contains("p === '$file'"));
    });
  }
}
