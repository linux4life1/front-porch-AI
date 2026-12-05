// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// At work is occupation + hours + weekday. Missing workDays is Mon–Fri.
// Fail closed on hours.

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/chat/presence_derive.dart';

const _morning = 9 * 60;
const _lateMorning = 11 * 60 + 30;
const _afternoon = 14 * 60 + 30;
const _evening = 18 * 60 + 30;

PresenceWhere d({
  String occupation = 'clerk', String hours = '9-5', int clockMinutes = _afternoon, int weekday = DateTime.tuesday, List<int>? workDays, bool isGroup = false, bool heldAway = false,
  bool inScene = true,
}) => derivePresence(
  occupation: occupation, hours: hours, clockMinutes: clockMinutes, weekday: weekday, workDays: workDays, heldAway: heldAway, inScene: inScene,
);

void main() {
  test(
    'the shift lights At work only inside the hours, and bad hours fail closed', () {
      expect(d(occupation: '', hours: '9-5'), PresenceWhere.withYou);
      expect(d(occupation: 'baker', hours: 'whenever'), PresenceWhere.withYou);

      expect(d(hours: '9-5', clockMinutes: _afternoon), PresenceWhere.atWork);
      expect(d(hours: '9-5', clockMinutes: _evening), PresenceWhere.withYou);

      // Period words used to match the named slice of the day. Hours are a clock
      // range now; "mornings" is not one, so At work cannot light.
      expect(
        d(occupation: 'teacher', hours: 'mornings', clockMinutes: _lateMorning), PresenceWhere.withYou,
      );
      expect(hoursMatch('mornings', _morning), isFalse);
      expect(parseWorkHoursRange('mornings'), isNull);
      expect(
        d(occupation: 'bartender', hours: 'evenings', clockMinutes: _afternoon), PresenceWhere.withYou,
      );
    },
  );

  test(
    'scene membership and the hold decide Away, and the hold outranks the shift', () {
      expect(
        d(hours: '9-5', clockMinutes: _evening, isGroup: true, inScene: false), PresenceWhere.away,
      );
      expect(
        d(hours: '9-5', clockMinutes: _evening, isGroup: false, inScene: false), PresenceWhere.away,
      );
      expect(
        d(
          hours: '9-5', clockMinutes: _afternoon, isGroup: false, inScene: true,
        ), PresenceWhere.atWork,
      );

      // A held member reads Away even mid-shift.
      expect(
        d(hours: '9-5', clockMinutes: _afternoon, heldAway: true), PresenceWhere.away,
      );
      // The hold sits above inScene too: held reads Away, not With you.
      expect(
        d(hours: '9-5', clockMinutes: _evening, inScene: true, heldAway: true), PresenceWhere.away,
      );
      // With no hold, mid-shift is still At work.
      expect(
        d(hours: '9-5', clockMinutes: _afternoon, heldAway: false), PresenceWhere.atWork,
      );
    },
  );

  test(
    'the hour range parses the forms the card writes and bounds it exactly', () {
      expect(d(hours: '9am-5pm', clockMinutes: _morning), PresenceWhere.atWork);
      expect(
        d(hours: '09:00–17:00', clockMinutes: _afternoon), PresenceWhere.atWork,
      );

      // 9-5 starts at 9:00, so 8:00 is outside.
      expect(hoursMatch('9-5', _morning), isTrue);
      expect(hoursMatch('9-5', 8 * 60), isFalse);

      // A 9:30 start is after 9:00 and on the clock by 10:00.
      expect(hoursMatch('9:30am–5pm', _morning), isFalse);
      expect(hoursMatch('9:30am–5pm', 10 * 60), isTrue);
      expect(hoursMatch('9:30am–5pm', _lateMorning), isTrue);

      // The writer and the reader agree on both formats.
      expect(formatWorkHoursRange(9 * 60, 17 * 60), '9am–5pm');
      expect(formatWorkHoursRange(9 * 60 + 30, 17 * 60 + 15), '9:30am–5:15pm');
      expect(parseWorkHoursRange('9am–5pm'), (9 * 60, 17 * 60));
      expect(parseWorkHoursRange('9:30am–5:15pm'), (9 * 60 + 30, 17 * 60 + 15));
      expect(parseWorkHoursRange('whenever'), isNull);
      expect(parseWorkHoursRange('dawn–dusk'), isNull);
    },
  );

  test('the stance and turn rules read Away off the prose', () {
    expect(groupTurnSkips(PresenceWhere.atWork), isTrue);
    expect(groupTurnSkips(PresenceWhere.away), isTrue);
    expect(groupTurnSkips(PresenceWhere.withYou), isFalse);

    // 1:1 Away and At work never skip; group Away and At work do.
    final atWork = derivePresence(
      occupation: 'clerk', hours: '9-5', clockMinutes: _afternoon, weekday: DateTime.tuesday, inScene: true,
    );
    final away = derivePresence(
      occupation: 'clerk', hours: '9-5', clockMinutes: _evening, weekday: DateTime.tuesday, inScene: false,
    );
    expect(atWork, PresenceWhere.atWork);
    expect(away, PresenceWhere.away);
    expect(groupTurnSkips(atWork), isTrue);
    expect(groupTurnSkips(away), isTrue);

    // Empty stance is not Away; here-words stay in scene.
    expect(stanceSaysAway(''), isFalse);
    expect(stanceSaysAway('  '), isFalse);
    expect(stanceSaysAway('standing by the porch rail'), isFalse);

    // Leaving, the next room, and out of sight all mark Away.
    expect(stanceSaysAway('She left the kitchen'), isTrue);
    expect(stanceSaysAway('in the next room'), isTrue);
    expect(stanceSaysAway('out of sight down the hall'), isTrue);
  });

  test(
    'workDays decide the weekday, including an overnight shift across midnight', () {
      // Missing workDays means Mon–Fri.
      expect(
        d(weekday: DateTime.saturday, clockMinutes: _afternoon), PresenceWhere.withYou,
      );
      expect(
        d(weekday: DateTime.tuesday, clockMinutes: _afternoon), PresenceWhere.atWork,
      );

      // An explicit every-day list is At work on Saturday.
      expect(
        d(
          weekday: DateTime.saturday, workDays: const [1, 2, 3, 4, 5, 6, 7], clockMinutes: _afternoon,
        ), PresenceWhere.atWork,
      );
      // A written empty list is never at work.
      expect(
        d(
          weekday: DateTime.tuesday, workDays: const [], clockMinutes: _afternoon,
        ), PresenceWhere.withYou,
      );

      // A Friday 10pm–2am shift is still running at Saturday 01:00.
      expect(
        d(
          hours: '10pm–2am', weekday: DateTime.saturday, clockMinutes: 60, workDays: kDefaultWorkDays,
        ), PresenceWhere.atWork,
      );
      // But a Saturday-only night shift is not the Friday one, so it is off.
      expect(
        d(
          hours: '10pm–2am', weekday: DateTime.saturday, clockMinutes: 60, workDays: const [DateTime.saturday],
        ), PresenceWhere.withYou,
      );

      expect(parseWorkDaysField(null, present: false), isNull);
      expect(parseWorkDaysField(const [], present: true), isEmpty);
      expect(parseWorkDaysField(const [1, 2, 99, '3'], present: true), [
        1, 2, 3,
      ]);
      expect(parseWorkDaysField(const [99, 'nope'], present: true), isNull);
      expect(parseWorkDaysField('weekdays', present: true), isNull);

      expect(resolveWorkDays(null), kDefaultWorkDays);
      expect(resolveWorkDays(const []), isEmpty);
    },
  );

  test(
    'the group member falls back to the library card, and its own hours win', () {
      // An empty extension falls back to the library's 9-5 morning shift.
      final fallback = workFieldsForGroupMember(
        copyOccupation: '', copyHours: '', copyOccupationBrief: '', libraryOccupation: 'meteorologist', libraryHours: '9-5', libraryOccupationBrief: 'Reads the sky from the station roof',
      );
      expect(fallback.occupationBrief, 'Reads the sky from the station roof');
      expect(
        derivePresence(
          occupation: fallback.occupation, hours: fallback.hours, clockMinutes: _morning, weekday: DateTime.tuesday, inScene: false,
        ), PresenceWhere.atWork,
      );

      // The fallback copies workDays too.
      final copied = workFieldsForGroupMember(
        copyOccupation: '', copyHours: '', copyWorkDays: null, libraryOccupation: 'bartender', libraryHours: '10pm–2am', libraryWorkDays: const [DateTime.friday, DateTime.saturday],
      );
      expect(copied.workDays, [DateTime.friday, DateTime.saturday]);

      // A copy with its own hours keeps missing workDays (Mon–Fri).
      final own = workFieldsForGroupMember(
        copyOccupation: 'clerk', copyHours: '9-5', copyWorkDays: null, libraryWorkDays: const [DateTime.saturday],
      );
      expect(own.workDays, isNull);
      expect(
        d(hours: own.hours, weekday: DateTime.saturday, workDays: own.workDays), PresenceWhere.withYou,
      );
    },
  );
}
