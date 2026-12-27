// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/services/waifu/waifu_reflection.dart';

void main() {
  test(
    'lessons stay scoped to one project and recall respects a budget',
    () async {
      final root = await Directory.systemTemp.createTemp('lesson');
      addTearDown(() => root.delete(recursive: true));
      final store = WaifuStore(root.path);
      final s = WaifuSession(
        folderRoot: root.path,
        coworker: CharacterCard(name: 'Clover'),
      );
      expect(s.autoLearn, isFalse);
      s.autoLearn = true;
      s.lessons.addAll(const [
        WaifuLesson('python, duration', 'omit zeros', automatic: true),
        WaifuLesson('docs', 'no'),
        WaifuLesson('', 'a'),
        WaifuLesson('', 'b'),
        WaifuLesson('', 'c'),
      ]);
      await store.saveLast(s);
      final loaded = (await store.loadLast())!;
      expect(loaded.autoLearn, isTrue);
      final matches = recallLessons(loaded.lessons, 'Fix Duration formatter');
      expect(matches.first.automatic, isTrue);
      expect(matches.map((m) => m.note), ['omit zeros', 'c', 'b']);
      expect(
        lessonContext(loaded.lessons, 'other'),
        isNot(contains('omit zeros')),
      );
      final other = WaifuSession(folderRoot: 'other', coworker: s.coworker);
      expect(lessonContext(other.lessons, 'duration'), isEmpty);
    },
  );
  test(
    'generated labels can miss a query but manual triggers remain strict',
    () {
      const auto = WaifuLesson(
        'zero-omit',
        'Skip empty duration units',
        automatic: true,
      );
      const manual = WaifuLesson('docs', 'Document duration units');
      expect(recallLessons([manual, auto], 'Format a duration'), [auto]);
      expect(recallLessons([manual, auto], 'Check a migration'), isEmpty);
    },
  );
  test('automatic notes reject malformed output and credential markers', () {
    for (final raw in [
      'NONE',
      'invalid',
      '{}',
      '{"trigger":"test","note":"API key is private"}',
    ]) {
      expect(parseLesson(raw), isNull);
    }
    expect(
      parseLesson('{"trigger":"duration","note":"Skip units with zero values"}')
          ?.automatic,
      isTrue,
    );
  });
}
