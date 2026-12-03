// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/utils/emotion_labels.dart';

void main() {
  group('EmotionLabels.nuancedToStandard', () {
    test('all mapped values are valid standard labels', () {
      for (final value in EmotionLabels.nuancedToStandard.values) {
        expect(
          EmotionLabels.all.contains(value),
          isTrue,
          reason: 'Mapped value "$value" should be a valid standard label',
        );
      }
    });
  });

  group('EmotionLabels.buildReclassifyPrompt', () {
    test('generates valid prompt for unknown emotion', () {
      final prompt = EmotionLabels.buildReclassifyPrompt(' derpstruck');
      expect(prompt.contains('derpstruck'), isTrue);
      expect(prompt.contains('admiration'), isTrue);
      expect(prompt.contains('joy'), isTrue);
      expect(prompt.contains('sadness'), isTrue);
    });

    test('prompt includes all standard labels', () {
      final prompt = EmotionLabels.buildReclassifyPrompt('unknown');
      for (final label in EmotionLabels.all) {
        expect(prompt.contains(label), isTrue, reason: 'Prompt should contain label "$label"');
      }
    });
  });
}
