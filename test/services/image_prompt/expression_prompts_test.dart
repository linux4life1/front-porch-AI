// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/image_prompt/expression_prompts.dart';
import 'package:front_porch_ai/utils/emotion_labels.dart';

void main() {
  group('Expression pack prompt data', () {
    test('the sets are real EmotionLabels.all labels, curated nests in full, '
        'and the full set is exactly 28', () {
      for (final e in kCuratedExpressionSet) {
        expect(
          EmotionLabels.all, contains(e), reason: 'curated label "$e" is not in EmotionLabels.all',
        );
        expect(
          kFullExpressionSet, contains(e), reason: 'curated label "$e" missing from the full set',
        );
      }
      for (final e in kFullExpressionSet) {
        expect(
          EmotionLabels.all, contains(e), reason: 'full-set label "$e" is not in EmotionLabels.all',
        );
      }
      expect(kFullExpressionSet, hasLength(28));
      expect(kFullExpressionSet.toSet(), hasLength(28));
      // affection and anticipation are ONNX-unreachable.
      expect(kFullExpressionSet, isNot(contains('affection')));
      expect(kFullExpressionSet, isNot(contains('anticipation')));
    });

    test('the modifier table and the framing suffix cover the full set '
        'with non-empty text', () {
      expect(
        kExpressionModifiers.keys.toSet(), equals(kFullExpressionSet.toSet()),
      );
      kExpressionModifiers.forEach((emotion, phrase) {
        expect(
          phrase.trim(), isNotEmpty, reason: 'modifier for "$emotion" is empty',
        );
      });
      expect(kExpressionFraming.trim(), isNotEmpty);
    });
  });

  test('kExpressionNegatives covers the full set with non-empty cues', () {
    expect(
      kExpressionNegatives.keys.toSet(), kFullExpressionSet.toSet(), reason:
          'every pack emotion needs its counter-cues (even if a backend ' 'ignores negatives)',
    );
    for (final entry in kExpressionNegatives.entries) {
      expect(entry.value.trim(), isNotEmpty, reason: entry.key);
    }
  });

  group('expressionEditInstruction (edit-path prompt)', () {
    test(
      'every full-set emotion reuses its geometry description behind an ' 'identity-preserving instruction; an unknown one falls back to its label', () {
        for (final e in kFullExpressionSet) {
          final ins = expressionEditInstruction(e);
          // Derived from the ONE modifier table (no drift between the two paths).
          expect(ins, contains(kExpressionModifiers[e]!), reason: e);
          expect(ins, contains('Change only the facial expression'), reason: e);
          // Keeps identity/composition (the reference image supplies those).
          expect(
            ins.toLowerCase(), contains('keep the same person'), reason: e,
          );
        }
        final unknown = expressionEditInstruction('smug');
        expect(unknown, contains('smug'));
      },
    );
  });
}
