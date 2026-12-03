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

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final dir = Directory('integration_test/support');

  test('the E2E support directory exists where the workflow expects it', () {
    expect(
      dir.existsSync(),
      isTrue,
      reason:
          'test-integrity.yml carves out integration_test/support/ by that '
          'exact prefix — if the directory moved, update both',
    );
  });

  test('nothing in it asserts anything', () {
    final offenders = <String>[];

    for (final f in dir.listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final src = f.readAsStringSync();
      for (final marker in const ['expect(', 'expectLater(']) {
        if (src.contains(marker)) {
          offenders.add('${f.path} contains $marker');
        }
      }
    }

    expect(
      offenders,
      isEmpty,
      reason:
          'These files are exempt from test-integrity.yml\'s BLOCKING half on '
          'the premise that they are harness, not evidence — a change to them '
          'is reported on the PR but does not require the '
          '`approved-test-change` label. An assertion living here would be a '
          'real check that could be weakened with nobody stopping it.\n\n'
          'Fix by moving the assertion into the suite that owns it, not by '
          'loosening this test.\n\nFound:\n  ${offenders.join('\n  ')}',
    );
  });
}
