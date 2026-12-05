// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/memory_service.dart';

void main() {
  group('MemoryService — pure logic tests', () {
    group('isWindowEligible (retrieval boundary + min-age gate)', () {
      const gate = MemoryService.kRagMinAgeMessages;

      bool eligible(String session, int positionEnd, {int boundary = 100}) =>
          MemoryService.isWindowEligible(
            candidateSessionId: session, currentSessionId: 's1', positionEnd: positionEnd, inContextStart: boundary,
          );

      test(
        'the visible context and the min-age gate both exclude, older is eligible', () {
          // A window fully inside the visible context is excluded.
          expect(eligible('s1', 120), isFalse);
          // Start 97, end 101 with boundary 100: the tail lines are ALSO in the
          // visible transcript, so injecting it is literal self-repetition. The
          // old start-only check let these through.
          expect(eligible('s1', 101), isFalse);

          // Exactly at the gate and inside it are both excluded.
          expect(eligible('s1', 100 - gate), isFalse);
          expect(eligible('s1', 100 - gate + 5), isFalse);

          // Strictly older than the gate is eligible.
          expect(eligible('s1', 100 - gate - 1), isTrue);
          expect(eligible('s1', 0), isTrue);

          // Other-session and Data Bank content is never age-gated.
          expect(eligible('other-session', 99), isTrue);
          expect(eligible('databank', -1), isTrue);
        },
      );
    });

    group('cosineSimilarity', () {
      test('the angle decides the score, and degenerate inputs return 0', () {
        expect(
          MemoryService.cosineSimilarity([1.0, 2.0, 3.0], [1.0, 2.0, 3.0]), closeTo(1.0, 0.0001),
        );
        expect(
          MemoryService.cosineSimilarity([1.0, 0.0, 0.0], [0.0, 1.0, 0.0]), closeTo(0.0, 0.0001),
        );
        expect(
          MemoryService.cosineSimilarity([1.0, 2.0, 3.0], [-1.0, -2.0, -3.0]), closeTo(-1.0, 0.0001),
        );

        // A 45-degree pair of normalised vectors.
        expect(
          MemoryService.cosineSimilarity([1.0, 0.0], [0.7071, 0.7071]), closeTo(0.7071, 0.001),
        );

        // Single-element vectors.
        expect(
          MemoryService.cosineSimilarity([5.0], [5.0]), closeTo(1.0, 0.0001),
        );
        expect(
          MemoryService.cosineSimilarity([5.0], [-5.0]), closeTo(-1.0, 0.0001),
        );
        expect(MemoryService.cosineSimilarity([0.0], [0.0]), 0.0);

        // High-dimensional.
        final a = List<double>.generate(100, (i) => i.toDouble());
        final b = List<double>.generate(100, (i) => i.toDouble());
        expect(MemoryService.cosineSimilarity(a, b), closeTo(1.0, 0.0001));

        // Degenerate: empty, mismatched lengths, and a zero vector.
        expect(MemoryService.cosineSimilarity([], []), 0.0);
        expect(
          MemoryService.cosineSimilarity([1.0, 2.0], [1.0, 2.0, 3.0]), 0.0,
        );
        expect(
          MemoryService.cosineSimilarity([0.0, 0.0, 0.0], [1.0, 2.0, 3.0]), 0.0,
        );
      });
    });

    group('RetrievedMemory', () {
      test('every field is carried, and characterId stays null when unset', () {
        const mem = RetrievedMemory(
          content: 'Test content', sessionId: 'session-1', positionStart: 0, positionEnd: 5, score: 0.85,
        );
        expect(mem.content, 'Test content');
        expect(mem.sessionId, 'session-1');
        expect(mem.positionStart, 0);
        expect(mem.positionEnd, 5);
        expect(mem.score, 0.85);
        expect(mem.characterId, isNull);

        const withChar = RetrievedMemory(
          content: 'Test content', characterId: 'char-1', sessionId: 'session-1', positionStart: 0, positionEnd: 5, score: 0.9,
        );
        expect(withChar.characterId, 'char-1');

        // cosineSimilarity returns -1 to 1, but retrieval filters by minScore,
        // so both ends of the retained range are representable.
        const top = RetrievedMemory(
          content: 'a', sessionId: 's', positionStart: 0, positionEnd: 1, score: 1.0,
        );
        const bottom = RetrievedMemory(
          content: 'b', sessionId: 's', positionStart: 0, positionEnd: 1, score: 0.0,
        );
        expect(top.score, 1.0);
        expect(bottom.score, 0.0);
      });
    });
  });
}
