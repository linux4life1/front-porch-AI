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

import 'package:front_porch_ai/services/chat/body_clock.dart';
import 'package:front_porch_ai/services/chat/story_clock.dart';

class TimeClockState {
  DateTime clock = StoryClock.representativeTime(StoryClock.todayAnchor(), 'morning');
  DateTime startDate = StoryClock.todayAnchor();
  bool passageOfTimeEnabled = true;
  String clockGateSource = 'porch_life';
  bool? clockGateLeftover;
  int turnsSinceClockMoved = 0; // stall backstop counter (not a pacing gate)
  bool canonicalClockWasSynthesised = false;
  bool oocSkipMovedClockThisTurn = false;
  bool namedReconcileExact = false;
  DateTime? _capturedClock;
  DateTime? _capturedStartDate;
  String? _capturedSessionId;

  int bodyWearMinutes = 0;

  int takeBodyWearMinutes() {
    final minutes = bodyWearMinutes;
    bodyWearMinutes = 0;
    _livedOwed = 0;
    return minutes;
  }

  bool get bodyBeatLivedOwed => bodyBeatLongSkip && bodyWearMinutes > 0;

  int _livedOwed = 0;

  bool bodyBeatOffScreen = false;

  bool bodyBeatLongSkip = false;

  bool bodyBeatSlept = false;

  String? _timePassedLabel;
  String? get bodyTimeLabel => _timePassedLabel;

  String? _needsSpanLabel;
  String? get needsSpanLabel => _needsSpanLabel;

  void clearBodyBeat() {
    bodyWearMinutes = 0;
    _livedOwed = 0;
    bodyBeatOffScreen = false;
    bodyBeatLongSkip = false;
    bodyBeatSlept = false;
    _timePassedLabel = null;
    _needsSpanLabel = null;
  }

  void noteBodyBeat({
    required int minutes,
    required bool nextMorning,
    required bool isSkip,
    required bool offScreen,
    String? skipDestination,
    bool slept = false,
  }) {
    final owed = _livedOwed;
    bodyBeatSlept = slept;
    _livedOwed = 0;
    final total = (minutes < 0 ? 0 : minutes) + owed;
    bodyWearMinutes = total;
    bodyBeatLongSkip = total >= kLongSkipMinutes;
    bodyBeatOffScreen = offScreen || bodyBeatLongSkip;
    _timePassedLabel = timePassedLabel(minutes: total, nextMorning: nextMorning, isSkip: isSkip);
    _needsSpanLabel = needsSpanForBeat(
      minutes: total,
      nextMorning: nextMorning,
      isSkip: isSkip,
      skipDestination: skipDestination,
    );
  }

  void noteLivedJump(int minutes, {String? destination}) {
    if (minutes < kLongSkipMinutes) return;
    noteBodyBeat(minutes: minutes, nextMorning: false, isSkip: false, offScreen: true, skipDestination: destination);
    _livedOwed = bodyWearMinutes;
  }

  String get timeOfDay => StoryClock.periodForHour(clock.hour);
  int get dayCount => StoryClock.dayCountFor(clock, startDate);
  String get narrativeWeekday => StoryClock.weekdayName(clock);
  String get storyClockIso => StoryClock.serializeClock(clock);
  String get displayClock => StoryClock.formatClock(clock);
  String get displayShortDate => StoryClock.formatShortDate(clock);

  void resetForFreshChat() {
    startDate = StoryClock.todayAnchor();
    clock = StoryClock.representativeTime(startDate, 'morning');
    turnsSinceClockMoved = 0;
    oocSkipMovedClockThisTurn = false;
    namedReconcileExact = false;
    passageOfTimeEnabled = true;
    clearBodyBeat();
    canonicalClockWasSynthesised = false;
    clearCapturedClock();
  }

  void seedFromV2OrExt({
    required int dayCount,
    required String timeOfDay,
    String? storyStartDate,
    String? storyStartTime,
    bool? passageOfTimeEnabled,
  }) {
    final anchor = StoryClock.parse(storyStartDate);
    final safeDay = dayCount.clamp(1, 9999);
    final DateTime current;
    if (anchor != null) {
      startDate = StoryClock.dateOnly(anchor);
      current = startDate.add(Duration(days: safeDay - 1));
    } else {
      final loaded = StoryClock.dateOnly(startDate);
      final today = StoryClock.todayAnchor();
      final liveDay = StoryClock.dateOnly(clock);
      if (loaded != today) {
        current = loaded.add(Duration(days: safeDay - 1));
      } else if (liveDay != today) {
        current = clock;
      } else {
        current = today;
        startDate = current.subtract(Duration(days: safeDay - 1));
      }
    }
    final hhmm = StoryClock.parseHHMM(storyStartTime);
    clock = hhmm != null
        ? DateTime.utc(current.year, current.month, current.day, hhmm.$1, hhmm.$2)
        : StoryClock.representativeTime(current, timeOfDay);
    turnsSinceClockMoved = 0;
    if (passageOfTimeEnabled != null) {
      this.passageOfTimeEnabled = passageOfTimeEnabled;
      clockGateSource = 'porch_life';
    }
  }

  void loadTimeScalars({
    required String timeOfDay,
    required int dayCount,
    required int startDayOfWeek,
    String? storyClock,
    String? storyStartDate,
  }) {
    clearCapturedClock();
    namedReconcileExact = false;

    final parsedClock = StoryClock.parse(storyClock);
    final anchor = StoryClock.parse(storyStartDate);
    final safeDay = dayCount < 1 ? 1 : dayCount;
    canonicalClockWasSynthesised = parsedClock == null || anchor == null;

    if (parsedClock != null && anchor != null) {
      clock = parsedClock;
      startDate = StoryClock.dateOnly(anchor);
    } else if (parsedClock != null) {
      clock = parsedClock;
      startDate = StoryClock.dateOnly(parsedClock).subtract(Duration(days: safeDay - 1));
    } else if (anchor != null) {
      startDate = StoryClock.dateOnly(anchor);
      clock = StoryClock.representativeTime(startDate.add(Duration(days: safeDay - 1)), timeOfDay);
    } else {
      final legacy = StoryClock.fromLegacy(
        timeOfDay: timeOfDay,
        dayCount: dayCount,
        startDayOfWeek: startDayOfWeek,
        today: StoryClock.todayAnchor(),
      );
      clock = legacy.clock;
      startDate = legacy.startDate;
    }
  }

  void captureLiveClock({String? sessionId}) {
    _capturedClock = clock;
    _capturedStartDate = startDate;
    _capturedSessionId = sessionId;
  }

  void restoreCapturedClock({String? sessionId}) {
    final captured = _capturedClock;
    if (captured == null) return;
    if (sessionId != null && _capturedSessionId != null && _capturedSessionId != sessionId) {
      return;
    }
    clock = captured;
    final start = _capturedStartDate;
    if (start != null) startDate = start;
  }

  void clearCapturedClock() {
    _capturedClock = null;
    _capturedStartDate = null;
    _capturedSessionId = null;
  }

  void rewindToBeforeIso(String? beforeIso) {
    final before = StoryClock.parse(beforeIso);
    if (before == null) return;
    clock = DateTime.utc(before.year, before.month, before.day, before.hour, before.minute);
  }
}
