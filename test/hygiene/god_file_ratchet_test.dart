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

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const int kGodFileBar = 500;
const String kBaselinePath = 'test/baselines/god_files.json';

bool _excluded(String path) =>
    path.endsWith('.g.dart') || RegExp(r'\.pb\w*\.dart$').hasMatch(path) || path.contains('grpc/generated');

Map<String, int> _census() {
  final counts = <String, int>{};
  for (final entity in Directory('lib').listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final path = entity.path.replaceAll('\\', '/');
    if (_excluded(path)) continue;
    counts[path] = entity.readAsLinesSync().length;
  }
  return counts;
}

void main() {
  test('god files only ever shrink, and no file ever becomes one', () {
    final baselineFile = File(kBaselinePath);
    expect(
      baselineFile.existsSync(),
      isTrue,
      reason:
          'the ratchet baseline is missing — it must never be deleted; '
          'an empty {} is the campaign\'s victory condition, absence is not',
    );
    final baseline = (jsonDecode(baselineFile.readAsStringSync()) as Map).map(
      (k, v) => MapEntry(k as String, (v as num).toInt()),
    );

    final counts = _census();
    final problems = <String>[];

    baseline.forEach((path, recorded) {
      final current = counts[path];
      if (current == null) {
        problems.add(
          '$path is in the baseline but no longer exists — delete its entry '
          '(deleted or renamed files leave the baseline; a rename must not '
          'carry god-file headroom to a new name).',
        );
        return;
      }
      if (current > recorded) {
        problems.add(
          '$path GREW: $recorded -> $current lines. Baseline files may only '
          'shrink. Extract something in this same change instead — see '
          'CLAUDE.md "Code File Size Limits".',
        );
      } else if (current < kGodFileBar) {
        problems.add(
          '$path is now $current lines — BELOW the bar. Delete its baseline '
          'entry in this change to lock the win in; rule 1 guards it from '
          'here on.',
        );
      } else if (current < recorded) {
        problems.add(
          '$path shrank: $recorded -> $current lines. Good — now lower its '
          'baseline entry to $current in this same change, so the freed '
          'headroom cannot silently grow back.',
        );
      }
    });

    counts.forEach((path, lines) {
      if (lines >= kGodFileBar && !baseline.containsKey(path)) {
        problems.add(
          '$path is $lines lines and NOT in the baseline. New god files are '
          'banned — split it before it crosses $kGodFileBar. The baseline '
          'only ever shrinks; adding entries needs the maintainer\'s '
          'approved-test-change label and an explicit decision.',
        );
      }
    });

    expect(problems, isEmpty, reason: 'god-file ratchet violations:\n\n${problems.join('\n\n')}');
  });
}
