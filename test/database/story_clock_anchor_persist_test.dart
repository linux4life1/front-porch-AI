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

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/chat/story_clock.dart';
import 'package:front_porch_ai/services/chat/time_service.dart';

TimeService makeService() => TimeService(
  onNotify: () {},
  onSaveChat: () async {},
  onSetPendingRealismMetadata: (_, _) {},
  onPatchLastMessageRealismState: (_, _, _) {},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;

  setUp(() => db = AppDatabase.forTesting());
  tearDown(() async => db.close());

  Future<void> freeze(String id, TimeService t) => db.patchSession(
    SessionsCompanion(
      id: Value(id),
      storyClock: Value(t.storyClockIso),
      storyStartDate: Value(t.storyStartDateIso),
      startDayOfWeek: Value(t.startDayOfWeekAnchor),
      timeOfDay: Value(t.timeOfDay),
      dayCount: Value(t.dayCount),
    ),
  );

  group('a legacy row is frozen on the open that first needs it', () {
    test('the invented date reaches the row, and a reload reproduces it', () async {
      await db.insertSession(
        SessionsCompanion.insert(
          id: 's-legacy',
          timeOfDay: const Value('evening'),
          dayCount: const Value(5),
          startDayOfWeek: const Value(1),
        ),
      );
      final row = await db.getSessionById('s-legacy');
      expect(row!.storyClock, isNull, reason: 'the state 96/109 chats were in');

      final first = makeService();
      first.loadTimeScalars(
        timeOfDay: row.timeOfDay,
        dayCount: row.dayCount,
        startDayOfWeek: row.startDayOfWeek,
        storyClock: row.storyClock,
        storyStartDate: row.storyStartDate,
      );
      expect(first.canonicalClockWasSynthesised, isTrue);
      await freeze('s-legacy', first);

      final frozen = await db.getSessionById('s-legacy');
      expect(frozen!.storyClock, first.storyClockIso);
      expect(frozen.storyStartDate, first.storyStartDateIso);
      expect(
        frozen.startDayOfWeek,
        first.startDayOfWeekAnchor,
        reason:
            'the legacy anchor column must agree with the new Day 1, or an '
            'external reader (a V2 card, an older app) sees two answers',
      );

      final second = makeService();
      second.loadTimeScalars(
        timeOfDay: frozen.timeOfDay,
        dayCount: frozen.dayCount,
        startDayOfWeek: frozen.startDayOfWeek,
        storyClock: frozen.storyClock,
        storyStartDate: frozen.storyStartDate,
      );

      expect(
        second.canonicalClockWasSynthesised,
        isFalse,
        reason: 'nothing is invented the second time, so nothing is rewritten',
      );
      expect(second.clock, first.clock);
      expect(second.startDate, first.startDate);
      expect(second.dayCount, 5, reason: 'Day 5 stays Day 5 across the freeze');
      expect(second.timeOfDay, 'evening');
    });

    test('the freeze is a partial write — it touches nothing else', () async {
      await db.insertSession(
        SessionsCompanion.insert(
          id: 's-partial',
          timeOfDay: const Value('morning'),
          dayCount: const Value(2),
          affectionScore: const Value(140),
          trustLevel: const Value(77),
          needsVector: const Value('{"hunger":61}'),
          summary: const Value('where we are'),
        ),
      );
      final t = makeService();
      t.loadTimeScalars(timeOfDay: 'morning', dayCount: 2, startDayOfWeek: 0);
      await freeze('s-partial', t);

      final after = await db.getSessionById('s-partial');
      expect(after!.storyClock, isNotNull);
      expect(after.affectionScore, 140);
      expect(after.trustLevel, 77);
      expect(after.needsVector, '{"hunger":61}');
      expect(after.summary, 'where we are');
    });

    test('a story with a fixed era keeps its era through the freeze', () async {
      await db.insertSession(
        SessionsCompanion.insert(
          id: 's-1887',
          timeOfDay: const Value('night'),
          dayCount: const Value(3),
          storyStartDate: const Value('1887-06-01'),
        ),
      );
      final row = await db.getSessionById('s-1887');
      final t = makeService();
      t.loadTimeScalars(
        timeOfDay: row!.timeOfDay,
        dayCount: row.dayCount,
        startDayOfWeek: row.startDayOfWeek,
        storyClock: row.storyClock,
        storyStartDate: row.storyStartDate,
      );
      await freeze('s-1887', t);

      final after = await db.getSessionById('s-1887');
      expect(StoryClock.parse(after!.storyClock), DateTime.utc(1887, 6, 3, 22, 30));
      expect(after.dayCount, 3);
      expect(after.storyStartDate, '1887-06-01');
    });
  });
}
