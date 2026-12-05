// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/chat/chat.dart';

void main() {
  group('variantSnippet', () {
    test('the word cap ellipsizes, think tags come out, and whitespace collapses', () {
      // Under the cap, the text is returned whole.
      expect(variantSnippet('Hello there friend'), 'Hello there friend');

      const text =
          'one two three four five six seven eight nine ten ' 'eleven twelve thirteen fourteen fifteen sixteen seventeen';
      expect(
        variantSnippet(text), 'one two three four five six seven eight nine ten ' 'eleven twelve thirteen fourteen fifteen…',
      );

      expect(variantSnippet('<think>\nplan</think>\nHello   there'), 'Hello there');
      expect(variantSnippet('   '), '');
    });
  });

  group('buildVariantOptions', () {
    test('the current variant is marked, counted, and a stale index clamps', () {
      final rows = buildVariantOptions(['Hi there', 'Hey you'], 1);
      expect(rows, hasLength(2));
      expect(rows[0].isCurrent, isFalse);
      expect(rows[1].isCurrent, isTrue);
      expect(rows[0].charCount, 'Hi there'.length);
      expect(rows[1].snippet, 'Hey you');

      // An index past the end still lands on the only row.
      expect(buildVariantOptions(['only'], 99).single.isCurrent, isTrue);
    });
  });

  group('shouldReadRoomForGreeting', () {
    test('the first greet keeps its starting emotion unless first_mes is empty', () {
      // The first greet never reads the room.
      expect(shouldReadRoomForGreeting(0), isFalse);
      // Alternatives do.
      expect(shouldReadRoomForGreeting(1), isTrue);
      expect(shouldReadRoomForGreeting(8), isTrue);

      // An authored overlay skips it.
      expect(shouldReadRoomForGreeting(1, hasAuthoredSeed: true), isFalse);

      // An empty first_mes makes the displayed greet 0 read the room, unless
      // the seed is authored.
      expect(shouldReadRoomForGreeting(0, firstMesEmpty: true), isTrue);
      expect(shouldReadRoomForGreeting(0, hasAuthoredSeed: true, firstMesEmpty: true), isFalse);
    });
  });
}
