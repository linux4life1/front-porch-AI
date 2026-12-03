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

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/chat/body_clock.dart';
import 'package:front_porch_ai/services/chat/story_clock.dart';
import 'package:front_porch_ai/services/chat/time_service/reply_jump.dart';
import 'package:front_porch_ai/services/chat/time_service/time_clock_state.dart';
import 'package:front_porch_ai/services/chat/time_skip/skip_verdict.dart';

final RegExp newDayCorroboration = RegExp(
  r'\b(sleep|slept|asleep|falls? asleep|wake|woke|waking|good.?night|'
  r'next (morning|day)|the following (morning|day)|overnight|'
  r'in the morning|calls? it a night|turn(s|ed|ing)? in for the night|'
  r'sunrise|daybreak|dawn broke)\b',
  caseSensitive: false,
);

class TimeClockApplier {
  TimeClockApplier({
    required this.state,
    required this.isPassageOfTimeEnabled,
    required this.onNotify,
    required this.onSetPendingRealismMetadata,
    required this.onPatchLastMessageRealismState,
    required this.onDayChanged,
  });

  final TimeClockState state;

  final bool Function() isPassageOfTimeEnabled;
  final void Function() onNotify;
  final void Function(String key, dynamic value) onSetPendingRealismMetadata;
  final void Function(String timeOfDay, int dayCount, String storyClockIso) onPatchLastMessageRealismState;

  final Future<void> Function(int dayBefore, {bool manual}) onDayChanged;

  Future<void> nudgeTimePeriod(int delta) async {
    final dayBefore = state.dayCount;
    final step = StoryClock.nudgeStepMinutes * (delta >= 0 ? 1 : -1);
    state.clock = StoryClock.addMinutes(state.clock, step);
    if (state.clock.isBefore(state.startDate)) {
      state.startDate = StoryClock.dateOnly(state.clock);
    }
    state.turnsSinceClockMoved = 0;
    onPatchLastMessageRealismState(state.timeOfDay, state.dayCount, state.storyClockIso);
    await onDayChanged(dayBefore, manual: true);
  }

  Future<void> applyFailureDrift({int? minutes}) async {
    if (!isPassageOfTimeEnabled()) return;
    if (state.oocSkipMovedClockThisTurn) {
      state.oocSkipMovedClockThisTurn = false;
      return;
    }
    await applyElapsed(minutes: minutes ?? StoryClock.failureDriftMinutes, newDay: false);
    onNotify();
  }

  Future<void> setClockDirect(DateTime newClock) async {
    final dayBefore = state.dayCount;
    final before = state.clock;
    _setClockPullingStartDate(newClock);
    state.noteLivedJump(state.clock.difference(before).inMinutes);
    state.turnsSinceClockMoved = 0;
    onPatchLastMessageRealismState(state.timeOfDay, state.dayCount, state.storyClockIso);
    await onDayChanged(dayBefore, manual: true);
  }

  void reclaimSkipOwnership() {
    state.oocSkipMovedClockThisTurn = true;
  }

  Future<void> applyReconciledClock(DateTime newClock) async {
    final dayBefore = state.dayCount;
    final oldClock = state.clock;
    final labelMins = minutesFromTimePassed(state.bodyTimeLabel);
    _setClockPullingStartDate(newClock);
    state.turnsSinceClockMoved = 0;
    state.namedReconcileExact = true;
    final delta = state.clock.difference(oldClock).inMinutes;
    final owed = state.bodyWearMinutes;
    final offScreen = state.bodyBeatOffScreen;
    if (labelMins != null) {
      final adjusted = labelMins + delta;
      state.noteBodyBeat(minutes: adjusted < 0 ? 0 : adjusted, nextMorning: false, isSkip: false, offScreen: false);
    }
    final stillOwed = owed + delta;
    state.bodyWearMinutes = stillOwed < 0 ? 0 : stillOwed;
    state.bodyBeatOffScreen = offScreen;
    await onDayChanged(dayBefore);
  }

  void _setClockPullingStartDate(DateTime newClock) {
    state.clock = DateTime.utc(newClock.year, newClock.month, newClock.day, newClock.hour, newClock.minute);
    if (state.clock.isBefore(state.startDate)) {
      state.startDate = StoryClock.dateOnly(state.clock);
    }
  }

  void setStartDate(DateTime newStart) {
    final anchored = StoryClock.dateOnly(newStart);
    state.clock = state.clock.add(anchored.difference(state.startDate));
    state.startDate = anchored;
    state.turnsSinceClockMoved = 0;
  }

  void advanceTimePeriods(int count) {
    if (!isPassageOfTimeEnabled()) return;
    final before = state.clock;
    for (var i = 0; i < count; i++) {
      state.clock = StoryClock.snapToNextPeriod(state.clock);
    }
    if (count > 0) {
      state.turnsSinceClockMoved = 0;
      state.oocSkipMovedClockThisTurn = true;
      final jumped = state.clock.difference(before).inMinutes;
      state.noteBodyBeat(minutes: jumped < 0 ? 0 : jumped, nextMorning: false, isSkip: false, offScreen: true);
      onSetPendingRealismMetadata('time_skip_to', '${state.displayShortDate} · ${state.displayClock}');
      final label = state.bodyTimeLabel;
      if (label != null && label.isNotEmpty) {
        onSetPendingRealismMetadata('time_passed', label);
      }
    }
  }

  Future<int> applyUserSkip(SkipVerdict verdict) async {
    if (!isPassageOfTimeEnabled()) {
      debugPrint('[Realism:Skip] passageOfTimeEnabled=false, ignoring');
      return 0;
    }
    final before = state.clock;
    final next = verdict.landing(before);
    if (next == null || !next.isAfter(before)) return 0;

    final dayBefore = state.dayCount;
    final skipped = next.difference(before).inMinutes;
    final rested = verdict.slept && skipped >= kRestedSleepMinutes;
    state.clock = next;
    state.turnsSinceClockMoved = 0;
    state.oocSkipMovedClockThisTurn = true;
    final destination = '${state.displayShortDate} · ${state.displayClock}';
    state.noteBodyBeat(
      minutes: skipped,
      nextMorning: rested && next.hour >= 4 && next.hour < 13,
      isSkip: true,
      offScreen: true,
      skipDestination: destination,
      slept: rested,
    );
    onSetPendingRealismMetadata('time_skip_to', destination);
    onSetPendingRealismMetadata(kSkipMinutesMeta, skipped);
    if (rested) onSetPendingRealismMetadata(kSkipSleptMeta, true);
    if (state.bodyBeatLongSkip) {
      onSetPendingRealismMetadata(kLongSkipMinutesMeta, skipped);
    }
    onNotify();
    debugPrint(
      '[Realism:Skip] → ${state.displayClock} ${state.displayShortDate} '
      '(Day ${state.dayCount})',
    );
    await onDayChanged(dayBefore);
    return skipped;
  }

  void renoteSkip(int minutes, {String? destination, bool slept = false}) {
    state.noteBodyBeat(
      minutes: minutes,
      nextMorning: false,
      isSkip: true,
      offScreen: true,
      skipDestination: destination,
      slept: slept,
    );
    onSetPendingRealismMetadata(kSkipMinutesMeta, minutes);
    if (slept) onSetPendingRealismMetadata(kSkipSleptMeta, true);
    if (state.bodyBeatLongSkip) {
      onSetPendingRealismMetadata(kLongSkipMinutesMeta, minutes);
    }
  }

  int _replySkipMinutes = 0;

  int takeReplySkipMinutes() {
    final minutes = _replySkipMinutes;
    _replySkipMinutes = 0;
    return minutes;
  }

  Future<int> applyReplyJump(ReplyJump jump, {bool slept = false}) => _applyLivedSkip(
    SkipVerdict(minutes: jump.minutes, until: jump.landsAt).landing(state.clock)!,
    slept: slept,
  );

  Future<int> _applyLivedSkip(DateTime next, {bool slept = false}) async {
    if (!next.isAfter(state.clock)) return 0;
    final dayBefore = state.dayCount;
    final skipped = next.difference(state.clock).inMinutes;
    final rested = slept && skipped >= kRestedSleepMinutes;
    state.clock = next;
    state.turnsSinceClockMoved = 0;
    state.oocSkipMovedClockThisTurn = true;
    state.namedReconcileExact = false;
    state.noteBodyBeat(
      minutes: skipped,
      nextMorning: false,
      isSkip: true,
      offScreen: true,
      skipDestination: '${state.displayShortDate} · ${state.displayClock}',
      slept: rested,
    );
    _replySkipMinutes += skipped;
    onNotify();
    debugPrint(
      '[Realism:Time] Reply skip → ${state.displayClock} '
      '${state.displayShortDate} (Day ${state.dayCount})',
    );
    await onDayChanged(dayBefore);
    return skipped;
  }

  Future<bool> applyElapsed({required int? minutes, required bool newDay, bool continuousInstant = false}) async {
    final dayBefore = state.dayCount;
    final clockBefore = state.clock;
    var moved = false;
    final namedHolds = state.namedReconcileExact && !newDay && !continuousInstant && (minutes == null || minutes <= 0);
    final m = StoryClock.resolvedElapsedMinutes(
      minutes: minutes,
      newDay: newDay,
      continuousInstant: continuousInstant || namedHolds,
    );
    if (m > 0 || newDay) state.namedReconcileExact = false;
    if (m > 0) {
      state.clock = state.clock.add(Duration(minutes: m));
      moved = true;
    }
    if (newDay) {
      state.clock = StoryClock.nextMorning(state.clock);
      moved = true;
    }
    var stalled = false;
    DateTime? stallFrom;
    if (moved) {
      state.turnsSinceClockMoved = 0;
    } else if (++state.turnsSinceClockMoved >= StoryClock.stallBackstopTurns) {
      stallFrom = state.clock;
      state.clock = StoryClock.snapToNextPeriod(state.clock);
      state.turnsSinceClockMoved = 0;
      moved = true;
      stalled = true;
      debugPrint('[Realism:Time] Stall backstop — snapped to ${state.timeOfDay}');
    }
    if (!stalled) {
      final jumped = newDay ? state.clock.difference(clockBefore).inMinutes : m;
      state.noteBodyBeat(
        minutes: jumped,
        nextMorning: newDay,
        isSkip: false,
        offScreen: newDay,
        slept: newDay && jumped >= kRestedSleepMinutes,
      );
    } else {
      state.noteBodyBeat(
        minutes: state.clock.difference(stallFrom!).inMinutes,
        nextMorning: false,
        isSkip: false,
        offScreen: false,
      );
    }
    debugPrint('[Realism:Time] committed $m min');
    await onDayChanged(dayBefore);
    return moved;
  }
}
