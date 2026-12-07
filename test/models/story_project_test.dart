// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/story_project.dart';

void main() {
  group('StoryBeat.fromJson', () {
    test('parses integer fields from int values, from double values (LLM '
        'output), and applies the defaults when fields are missing', () {
      final beat = StoryBeat.fromJson({
        'number': 1, 'type': 'Action', 'description': 'A test beat', 'emotional_shift': 'calm', 'valence': -2, 'pacing': 2,
      });
      expect(beat.number, 1);
      expect(beat.valence, -2);
      expect(beat.pacing, 2);

      final fromDouble = StoryBeat.fromJson({
        'number': 1.0, 'type': 'Action', 'description': 'A test beat', 'emotional_shift': 'calm', 'valence': -2.0, 'pacing': 2.0,
      });
      expect(fromDouble.number, 1);
      expect(fromDouble.valence, -2);
      expect(fromDouble.pacing, 2);

      final bare = StoryBeat.fromJson({});
      expect(bare.number, 1);
      expect(bare.valence, 0);
      expect(bare.pacing, 1);
    });
  });

  group('StoryScene.fromJson', () {
    test('parses integer fields from int values, from double values (LLM '
        'output), and applies the defaults when fields are missing', () {
      final scene = StoryScene.fromJson({'number': 3, 'valence': 5});
      expect(scene.number, 3);
      expect(scene.valence, 5);

      final fromDouble = StoryScene.fromJson({'number': 3.0, 'valence': 5.0});
      expect(fromDouble.number, 3);
      expect(fromDouble.valence, 5);

      final bare = StoryScene.fromJson({});
      expect(bare.number, 1);
      expect(bare.valence, 0);
    });
  });

  group('StoryAct.fromJson', () {
    test('parses number from an int value, from a double value (LLM output), '
        'and applies the default when number is missing', () {
      final act = StoryAct.fromJson({'number': 2});
      expect(act.number, 2);

      final fromDouble = StoryAct.fromJson({'number': 2.0});
      expect(fromDouble.number, 2);

      final bare = StoryAct.fromJson({});
      expect(bare.number, 1);
    });
  });

  group('StoryLoreEntry.fromJson', () {
    test('parses integer fields from int values, from double values (LLM '
        'output), and applies the defaults when fields are missing', () {
      final entry = StoryLoreEntry.fromJson({
        'topic': 'Magic', 'detail': 'It exists', 'valid_from_act': 2, 'valid_from_scene': 3,
      });
      expect(entry.validFromAct, 2);
      expect(entry.validFromScene, 3);

      final fromDouble = StoryLoreEntry.fromJson({
        'topic': 'Magic', 'detail': 'It exists', 'valid_from_act': 2.0, 'valid_from_scene': 3.0,
      });
      expect(fromDouble.validFromAct, 2);
      expect(fromDouble.validFromScene, 3);

      final bare = StoryLoreEntry.fromJson({'topic': '', 'detail': ''});
      expect(bare.validFromAct, 1);
      expect(bare.validFromScene, 1);
    });
  });

  group('StoryProject.fromJson', () {
    test('parses actCount and lastReadPageIndex from int and double values '
        '(LLM output), and applies the defaults when integer fields are ' 'missing', () {
      final project = StoryProject.fromJson({'act_count': 5});
      expect(project.actCount, 5);

      final fromDouble = StoryProject.fromJson({'act_count': 5.0});
      expect(fromDouble.actCount, 5);

      final page = StoryProject.fromJson({'last_read_page_index': 4.0});
      expect(page.lastReadPageIndex, 4);

      final bare = StoryProject.fromJson({});
      expect(bare.actCount, 3);
      expect(bare.lastReadPageIndex, 0);
    });
  });
}
