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

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/message_clock.dart';
import 'package:front_porch_ai/services/chat/story_clock.dart';
import 'package:front_porch_ai/services/chat/time_service.dart';
import 'package:front_porch_ai/services/chat/time_skip/time_skip.dart';

void applyOnePathClock(TimeService t, Map<String, dynamic> realism) {
  final user = ChatMessage(text: 'Hi.', sender: 'You', isUser: true);
  final bot = ChatMessage(text: 'Ok.', sender: 'Nia', isUser: false, metadata: {'realism_state': realism});
  backfillSlotClocks([user, bot], liveClock: t.clock, startDate: t.startDate);
  t.applySlotClock(resolved: slotClockAfter(bot.metadata));
}

TimeService makeService({void Function(String, dynamic)? onPending}) => TimeService(
  onNotify: () {},
  onSaveChat: () async {},
  onSetPendingRealismMetadata: onPending ?? (_, _) {},
  onPatchLastMessageRealismState: (_, _, _) {},
);

void seedFixed(TimeService t) => t.seedFromV2OrExt(dayCount: 3, timeOfDay: 'evening', storyStartDate: '2026-06-30');

void main() {
  group('a synthesised story date is reported so it can be frozen', () {
    test('a pre-calendar row announces that it was invented', () {
      final t = makeService();
      t.loadTimeScalars(timeOfDay: 'morning', dayCount: 5, startDayOfWeek: 1);

      expect(
        t.canonicalClockWasSynthesised,
        isTrue,
        reason:
            'the loader is the only place that knows the date was made up. '
            'If it does not say so, the caller cannot write it back, and the '
            'chat gets a different date the next time it is opened',
      );
      expect(t.dayCount, 5);
      expect(t.timeOfDay, 'morning');
      expect(t.narrativeWeekday, 'Friday');
    });

    test('a row that already carries both columns claims nothing', () {
      final t = makeService();
      t.loadTimeScalars(
        timeOfDay: 'morning',
        dayCount: 1,
        startDayOfWeek: 1,
        storyClock: '2026-07-02T21:40:00.000Z',
        storyStartDate: '2026-06-30',
      );

      expect(
        t.canonicalClockWasSynthesised,
        isFalse,
        reason:
            're-writing a row that is already correct on every single chat '
            'open is a pointless write on the hot open path',
      );
      expect(t.clock, DateTime.utc(2026, 7, 2, 21, 40));
    });
  });

  group('a half-populated row is completed from the story, not the calendar', () {
    test('an anchor without a clock counts Day N forward from Day 1', () {
      final t = makeService();
      t.loadTimeScalars(timeOfDay: 'evening', dayCount: 3, startDayOfWeek: 0, storyStartDate: '1887-06-01');

      expect(t.clock, DateTime.utc(1887, 6, 3, 18, 30));
      expect(t.dayCount, 3);
      expect(t.startDate, DateTime.utc(1887, 6, 1));
    });

    test('a clock without an anchor puts Day 1 behind it, not on today', () {
      final t = makeService();
      t.loadTimeScalars(timeOfDay: 'evening', dayCount: 4, startDayOfWeek: 0, storyClock: '2026-07-02T18:30:00.000Z');

      expect(t.clock, DateTime.utc(2026, 7, 2, 18, 30));
      expect(
        t.startDate,
        DateTime.utc(2026, 6, 29),
        reason:
            'Day 4 means Day 1 was three days ago; deriving it from the '
            'wall calendar instead made Day N a function of when you opened '
            'the chat rather than of the story',
      );
      expect(t.dayCount, 4);
    });
  });

  group('a swipe on an old message must not drag the timeline to today', () {
    test('a pre-calendar snapshot is read against this story\'s Day 1', () {
      final t = makeService();
      seedFixed(t); // Day 1 = 2026-06-30.

      applyOnePathClock(t, {'timeOfDay': 'evening', 'dayCount': 2});

      expect(
        t.clock,
        DateTime.utc(2026, 7, 1, 18, 30),
        reason:
            'Day 2 of THIS story is the day after its Day 1. Synthesising '
            'it against the real calendar moved the whole conversation onto '
            'whatever date the user happened to be swiping on — mid-chat, and '
            'contradicting every message above it',
      );
      expect(t.dayCount, 2);
      expect(t.timeOfDay, 'evening');
    });

    test('the snapshot may still re-anchor Day 1 when it carries one', () {
      final t = makeService();
      seedFixed(t);
      t.loadTimeScalars(timeOfDay: 'evening', dayCount: 2, startDayOfWeek: 1, storyStartDate: '1887-06-01');
      applyOnePathClock(t, {'timeOfDay': 'morning', 'dayCount': 2, 'storyStartDate': '1887-06-01'});
      expect(t.clock, DateTime.utc(1887, 6, 2, 9, 0));
      expect(t.dayCount, 2);
    });
  });

  group('quoted speech is not a time machine', () {
    Future<int> readerCalls(TimeService t, String line) async {
      var calls = 0;
      final step = PlayerSkip(
        time: t,
        reader: SkipReader(
          fireLLMEval: (_) async {
            calls++;
            return '{"skip": false, "minutes": 0, "until": "", "gap": "none"}';
          },
          stripThinkBlocks: (s) => s,
        ),
      );
      await step.apply(line);
      return calls;
    }

    test('"a new video next week?" does not jump the story seven days', () async {
      final t = makeService();
      seedFixed(t); // Thu 2026-07-02, 18:30, Day 3.
      final before = t.clock;

      final calls = await readerCalls(
        t,
        '*I trail off slowly* "Mistress? will you give your donors a new '
        'video next week?" *I lead on as I look up at you*',
      );

      expect(calls, 0);
      expect(
        t.clock,
        before,
        reason:
            'asking about next week is not going to next week. This exact '
            'line moved a real chat from Day 1 to Day 8',
      );
      expect(t.dayCount, 3);
    });

    test('"why wait till next week" does not either', () async {
      final t = makeService();
      seedFixed(t);
      final before = t.clock;
      final calls = await readerCalls(
        t,
        '*I tease playfully* "why wait till next week for the Gym video, do '
        'it tomorrow"',
      );
      expect(calls, 0);
      expect(t.clock, before);
    });

    test('"we just woke up a few hours ago" does not cost a day', () async {
      final t = makeService();
      seedFixed(t);
      final before = t.clock;

      final calls = await readerCalls(
        t,
        '*I mumble softly* "I feel tired now, even though we just woke up a '
        'few hours ago.. I just want to cuddle"',
      );

      expect(calls, 0);
      expect(
        t.clock,
        before,
        reason:
            'the sentence says the waking already happened, hours ago and '
            'behind us. Matching `woke up` fired nextMorning and threw the '
            'story to 8am the following day',
      );
    });

    test('a narrated skip in the same message is still read', () {
      expect(
        mightSkipTime(
          '*I lick you clean* "Same time next week" *I moan*  '
          '(OOC: fast forward to next week)',
        ),
        isTrue,
      );
    });

    test('narration outside quotes is still read', () {
      expect(mightSkipTime('*we drive for several hours*'), isTrue);
      expect(mightSkipTime('(OOC: timeskip to the next morning)'), isTrue);
    });

    test('curly quotes are speech too', () async {
      final t = makeService();
      seedFixed(t);
      final before = t.clock;
      final calls = await readerCalls(t, '“I will see you next week,” she smiled.');
      expect(calls, 0);
      expect(
        t.clock,
        before,
        reason:
            'phones and word processors produce these by default, so a '
            'straight-quotes-only strip would leave the bug alive for anyone '
            'typing on one',
      );
    });

    test('an unterminated quote is still read', () {
      expect(
        mightSkipTime('*she said* "several hours pass and the rain stops'),
        isTrue,
        reason:
            'a lone quote mark must not swallow the rest of the message — '
            'the conservative direction is to ask the reader',
      );
    });

    test('a spoken skip does not silently steal the turn from the eval', () async {
      final pending = <String, dynamic>{};
      final t = makeService(onPending: (k, v) => pending[k] = v);
      seedFixed(t);

      await readerCalls(t, '"maybe next week," she said, not looking up');

      expect(pending['time_skip_to'], isNull, reason: 'no skip happened, so no skip chip and no claim on the turn');
      expect(t.skipOwnsTurn, isFalse);
    });
  });

  group('the wall clock is read in exactly one place', () {
    test('two loads of the same legacy row agree with each other', () {
      final a = makeService();
      final b = makeService();
      const args = (
        timeOfDay: 'afternoon',
        dayCount: 6,
        startDayOfWeek: 3,
        storyClock: '2026-07-02T14:30:00.000Z',
        storyStartDate: '2026-06-27',
      );
      for (final t in [a, b]) {
        t.loadTimeScalars(
          timeOfDay: args.timeOfDay,
          dayCount: args.dayCount,
          startDayOfWeek: args.startDayOfWeek,
          storyClock: args.storyClock,
          storyStartDate: args.storyStartDate,
        );
      }
      expect(a.clock, b.clock);
      expect(a.startDate, b.startDate);
      expect(a.clock, DateTime.utc(2026, 7, 2, 14, 30));
      expect(StoryClock.dayCountFor(a.clock, a.startDate), 6);
    });
  });
}
