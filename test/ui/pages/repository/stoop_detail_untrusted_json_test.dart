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
  test('the Stoop detail panel never casts untrusted card JSON with as List', () {
    final src = File('lib/ui/pages/repository/stoop_card_detail_page.dart').readAsStringSync();

    final offenders = <String>[
      for (final line in src.split('\n'))
        if (RegExp(r'as List\??').hasMatch(line) && !line.trimLeft().startsWith('//')) line.trim(),
    ];
    expect(
      offenders,
      isEmpty,
      reason:
          'a wrong-typed field in a stranger\'s card would throw here and '
          'blank the whole detail panel — use `is List` and omit the section',
    );

    expect(src, contains("final raw = d.card['alternate_greetings'];"));
    expect(src, contains('raw is List ? raw : const []'));
    expect(src, contains('rawMembers is List'));
  });
}
