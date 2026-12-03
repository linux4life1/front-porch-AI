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

class StoryClock {
  StoryClock._();

  static const int maxMinutesPerTurn = 180;

  static const int failureDriftMinutes = 5;

  static const int conversationalFloorMinutes = 2;

  static const int stallBackstopTurns = 12;

  static const List<String> periods = ['dawn', 'morning', 'late_morning', 'afternoon', 'evening', 'night'];

  static const Map<String, (int, int)> _representative = {
    'dawn': (6, 0),
    'morning': (9, 0),
    'late_morning': (11, 30),
    'afternoon': (14, 30),
    'evening': (18, 30),
    'night': (22, 30),
  };

  static const List<String> _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  static const List<String> _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static String periodForHour(int hour) {
    if (hour >= 5 && hour < 8) return 'dawn';
    if (hour >= 8 && hour < 11) return 'morning';
    if (hour >= 11 && hour < 13) return 'late_morning';
    if (hour >= 13 && hour < 17) return 'afternoon';
    if (hour >= 17 && hour < 21) return 'evening';
    return 'night';
  }

  static DateTime representativeTime(DateTime date, String period) {
    final (h, m) = _representative[period] ?? _representative['morning']!;
    return DateTime.utc(date.year, date.month, date.day, h, m);
  }

  static DateTime dateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  static DateTime todayAnchor() {
    final now = DateTime.now();
    return DateTime.utc(now.year, now.month, now.day);
  }

  static DateTime nextMorning(DateTime clock) {
    final d = dateOnly(clock);
    final morning = DateTime.utc(d.year, d.month, d.day, 8);
    return clock.hour < 8 ? morning : DateTime.utc(d.year, d.month, d.day + 1, 8);
  }

  static int dayCountFor(DateTime clock, DateTime startDate) {
    final days = dateOnly(clock).difference(dateOnly(startDate)).inDays + 1;
    return days < 1 ? 1 : days;
  }

  static int morningDayCountFor(DateTime clock, DateTime startDate) =>
      dayCountFor(clock.hour < 8 ? clock.subtract(const Duration(days: 1)) : clock, startDate);

  static DateTime snapToNextPeriod(DateTime clock) {
    final date = dateOnly(clock);
    for (final p in periods) {
      final t = representativeTime(date, p);
      if (t.isAfter(clock)) return t;
    }
    return representativeTime(date.add(const Duration(days: 1)), 'dawn');
  }

  static DateTime snapToPreviousPeriod(DateTime clock) {
    final date = dateOnly(clock);
    for (final p in periods.reversed) {
      final t = representativeTime(date, p);
      if (t.isBefore(clock)) return t;
    }
    return representativeTime(date.subtract(const Duration(days: 1)), 'night');
  }

  static const int nudgeStepMinutes = 30;

  static DateTime addMinutes(DateTime clock, int minutes) => clock.add(Duration(minutes: minutes));

  static DateTime nextNamedClock(DateTime clock, int hour, int minute) {
    final today = DateTime.utc(clock.year, clock.month, clock.day, hour, minute);
    return today.isAfter(clock) ? today : DateTime.utc(clock.year, clock.month, clock.day + 1, hour, minute);
  }

  static DateTime nextNamedPeriod(DateTime clock, String period) {
    final canon = period == 'late morning' ? 'late_morning' : period;
    final today = representativeTime(dateOnly(clock), canon);
    return today.isAfter(clock) ? today : representativeTime(dateOnly(clock).add(const Duration(days: 1)), canon);
  }

  static ({DateTime clock, DateTime startDate}) fromLegacy({
    required String timeOfDay,
    required int dayCount,
    required int startDayOfWeek,
    required DateTime today,
  }) {
    final safeDay = dayCount < 1 ? 1 : dayCount;
    var current = dateOnly(today);
    if (startDayOfWeek >= 1 && startDayOfWeek <= 7) {
      final legacyWeekday = ((startDayOfWeek - 1 + (safeDay - 1)) % 7) + 1;
      final shift = (current.weekday - legacyWeekday + 7) % 7;
      current = current.subtract(Duration(days: shift));
    }
    return (clock: representativeTime(current, timeOfDay), startDate: current.subtract(Duration(days: safeDay - 1)));
  }

  static String serializeClock(DateTime clock) =>
      DateTime.utc(clock.year, clock.month, clock.day, clock.hour, clock.minute).toIso8601String();

  static String serializeDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  static (int, int)? parseHHMM(String? hhmm) {
    if (hhmm == null) return null;
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(hhmm.trim());
    if (m == null) return null;
    final h = int.parse(m.group(1)!);
    final min = int.parse(m.group(2)!);
    if (h > 23 || min > 59) return null;
    return (h, min);
  }

  static DateTime? parse(String? iso) {
    if (iso == null || iso.isEmpty) return null;
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return null;
    return DateTime.utc(parsed.year, parsed.month, parsed.day, parsed.hour, parsed.minute);
  }

  static String weekdayName(DateTime d) => _weekdays[d.weekday - 1];

  static String monthName(DateTime d) => _months[d.month - 1];

  static String _ordinal(int day) {
    if (day >= 11 && day <= 13) return '${day}th';
    switch (day % 10) {
      case 1:
        return '${day}st';
      case 2:
        return '${day}nd';
      case 3:
        return '${day}rd';
      default:
        return '${day}th';
    }
  }

  static String formatClock(DateTime clock) {
    final h12 = clock.hour % 12 == 0 ? 12 : clock.hour % 12;
    final mm = clock.minute.toString().padLeft(2, '0');
    return '$h12:$mm ${clock.hour < 12 ? 'AM' : 'PM'}';
  }

  static String formatDate(DateTime clock, {required int realYear}) {
    final base = '${weekdayName(clock)}, ${monthName(clock)} ${_ordinal(clock.day)}';
    return clock.year == realYear ? base : '$base, ${clock.year}';
  }

  static int yearAnchorFor(DateTime clock, DateTime startDate, {required int realYear}) =>
      (startDate.year - realYear).abs() <= 1 ? clock.year : realYear;

  static String formatShortDate(DateTime clock) =>
      '${weekdayName(clock).substring(0, 3)}, '
      '${monthName(clock).substring(0, 3)} ${clock.day}';

  static String clockPhrase(DateTime clock) {
    const phrases = {
      'dawn': 'at dawn',
      'morning': 'in the morning',
      'late_morning': 'in the late morning',
      'afternoon': 'in the afternoon',
      'evening': 'in the evening',
      'night': 'at night',
    };
    final h12 = clock.hour % 12 == 0 ? 12 : clock.hour % 12;
    final mm = clock.minute.toString().padLeft(2, '0');
    return '$h12:$mm ${phrases[periodForHour(clock.hour)]}';
  }

  static String periodLabel(String period) =>
      period.split('_').map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1)).join(' ');

  static bool isRunning({required bool passageOfTimeEnabled}) => passageOfTimeEnabled;

  static int resolvedElapsedMinutes({required int? minutes, required bool newDay, required bool continuousInstant}) {
    if (newDay) return (minutes ?? 0).clamp(0, maxMinutesPerTurn);
    if (continuousInstant) return 0;
    if (minutes == null || minutes < 0) return conversationalFloorMinutes;
    if (minutes == 0) return conversationalFloorMinutes;
    return minutes.clamp(0, maxMinutesPerTurn);
  }
}

bool derivedPassageOfTimeEnabled({required bool porchLifeDefault}) => porchLifeDefault;
