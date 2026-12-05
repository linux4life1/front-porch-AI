// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Clock-out crumbs and rare speech. Most shifts leave nothing.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/chat/episode_crumbs.dart';
import 'package:front_porch_ai/services/chat/journal_physics.dart';
import 'package:front_porch_ai/services/chat/presence_derive.dart';

DateTime t(int day, int hour, [int minute = 0]) =>
    DateTime.utc(2026, 6, day, hour, minute); // June 2026: 1=Mon

JournalMemoryData card({
  String content = 'c', double heat = 1.0, String? kind, String? episode, String? occupation, int? storyDay,
}) {
  final meta = <String, dynamic>{
    'kind': ?kind, 'episode': ?episode, 'occupation': ?occupation, 'storyDay': ?storyDay,
  };
  return JournalMemoryData(
    id: content, sessionId: 's1', characterId: 'mara', content: content, category: 'moment', heat: heat, accessCount: 0, pinned: false, dimensions: 0, metadata: meta.isEmpty ? null : jsonEncode(meta),
    createdAt: DateTime(2026), lastAccessedAt: DateTime(2026), updatedAt: DateTime(2026),
  );
}

void main() {
  group('clockedOutOfShift', () {
    test('a shift that ends between the two timestamps is a clock-out', () {
      // 2pm to 8pm on a Tuesday crosses the 5pm end.
      expect(
        clockedOutOfShift(
          occupation: 'librarian', hours: '9am–5pm', before: t(2, 14), after: t(2, 20),
        ), isTrue,
      );
      // 2pm to 3pm does not.
      expect(
        clockedOutOfShift(
          occupation: 'librarian', hours: '9am–5pm', before: t(2, 14), after: t(2, 15),
        ), isFalse,
      );
      // Leaving at 2pm and returning the next day still counts: that shift ended.
      expect(
        clockedOutOfShift(
          occupation: 'librarian', hours: '9am–5pm', before: t(2, 14), after: t(3, 14),
        ), isTrue,
      );
      // Already past the shift, so there is nothing to clock out of.
      expect(
        clockedOutOfShift(
          occupation: 'librarian', hours: '9am–5pm', before: t(2, 18), after: t(2, 22),
        ), isFalse,
      );
    });

    test('the workdays, the occupation and the direction all gate it', () {
      // Saturday with a weekdays-only roster is not a work day.
      expect(
        clockedOutOfShift(
          occupation: 'librarian', hours: '9am–5pm', workDays: kDefaultWorkDays, before: t(6, 14), after: t(6, 20),
        ), isFalse,
      );
      // An overnight Friday shift runs into Saturday 3am.
      expect(
        clockedOutOfShift(
          occupation: 'bartender', hours: '10pm–2am', workDays: const [
            DateTime.monday, DateTime.tuesday, DateTime.wednesday, DateTime.thursday, DateTime.friday,
          ], before: t(5, 23), after: t(6, 3),
        ), isTrue,
      );
      // No occupation never clocks out.
      expect(
        clockedOutOfShift(
          occupation: '', hours: '9am–5pm', before: t(2, 14), after: t(2, 20),
        ), isFalse,
      );
      // A backward nudge is not a clock-out.
      expect(
        clockedOutOfShift(
          occupation: 'librarian', hours: '9am–5pm', before: t(2, 20), after: t(2, 14),
        ), isFalse,
      );
    });
  });

  group('mint roll and line', () {
    test('the mint roll, the stable line and the brief all behave', () {
      // One in four seeds mints.
      expect(shouldMintWorkCrumb(0), isTrue);
      expect(shouldMintWorkCrumb(1), isFalse);
      expect(shouldMintWorkCrumb(4), isTrue);

      // The same seed writes the same line.
      expect(
        workCrumbContent(
          occupation: 'librarian', occupationBrief: 'shelves returns', seed: 0,
        ), workCrumbContent(
          occupation: 'librarian', occupationBrief: 'shelves returns', seed: 0,
        ),
      );
      expect(
        workCrumbSeed(
          sessionId: 's', characterId: 'c', storyDay: 3, shiftEndMinutes: 17 * 60,
        ), workCrumbSeed(
          sessionId: 's', characterId: 'c', storyDay: 3, shiftEndMinutes: 17 * 60,
        ),
      );

      // The brief template is skipped when the brief is empty...
      for (var s = 0; s < 40; s++) {
        final line = workCrumbContent(
          occupation: 'librarian', occupationBrief: '', seed: s,
        );
        expect(line.contains('turning over this:'), isFalse);
      }
      // ...and survives when present.
      var sawBrief = false;
      for (var s = 0; s < 40; s++) {
        final line = workCrumbContent(
          occupation: 'librarian', occupationBrief: 'shelves returns', seed: s,
        );
        if (line.contains('shelves returns')) sawBrief = true;
      }
      expect(sawBrief, isTrue);
    });
  });

  group('speechImpulse', () {
    test('a fresh episode may speak, an old one only on the rare rhyme roll', () {
      final fresh = speechImpulse(
        injected: [
          card(
            content:
                'I clocked out with a small argument from librarian still in my teeth.',
            heat: 1.0, kind: 'episode', episode: 'work',
          ),
        ], lastWords: '(OOC: six hours later)', seed: 1,
      );
      expect(fresh, contains('On their mind'));
      expect(fresh, contains('clocked out'));

      // An old crumb with nothing to rhyme with stays silent.
      expect(
        speechImpulse(
          injected: [
            card(
              content: 'the stall with the burnt sugar', heat: 0.5, kind: 'episode',
            ),
          ], lastWords: 'how is the weather', seed: 0,
        ), isNull,
      );

      // One that rhymes may speak on the rare roll...
      final rhymed = speechImpulse(
        injected: [
          card(
            content: 'the stall with the burnt sugar', heat: 0.5, kind: 'episode',
          ),
        ], lastWords: 'want to get food at that stall later', seed: 0,
      );
      expect(rhymed, contains('burnt sugar'));
      // ...and stays quiet off it.
      expect(
        speechImpulse(
          injected: [
            card(
              content: 'the stall with the burnt sugar', heat: 0.5, kind: 'episode',
            ),
          ], lastWords: 'want to get food at that stall later', seed: 1,
        ), isNull,
      );
    });
  });

  group('episode physics', () {
    test(
      'episode cards cool at the base rate, name their episode, and mint once a day', () {
        final c = card(kind: 'episode', episode: 'work', heat: 1.0);
        expect(JournalPhysics.isEpisodeCard(c), isTrue);
        expect(JournalPhysics.cooledHeat(c), closeTo(0.85, 1e-9));

        // work/job/shift all name the same work episode.
        final named = card(
          kind: 'episode', episode: 'work', occupation: 'librarian',
        );
        expect(JournalPhysics.episodeCardMentioned(named, {'work'}), isTrue);
        expect(
          JournalPhysics.episodeCardMentioned(named, {'librarian'}), isTrue,
        );
        expect(
          JournalPhysics.episodeCardMentioned(named, {'weather'}), isFalse,
        );

        // One work episode per story-day.
        final cards = [card(kind: 'episode', episode: 'work', storyDay: 3)];
        expect(alreadyHasWorkEpisodeToday(cards: cards, storyDay: 3), isTrue);
        expect(alreadyHasWorkEpisodeToday(cards: cards, storyDay: 4), isFalse);
      },
    );
  });
}
