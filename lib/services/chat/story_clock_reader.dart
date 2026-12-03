// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/body_clock.dart';
import 'package:front_porch_ai/services/chat/message_clock.dart';
import 'package:front_porch_ai/services/chat/session_open_window.dart';
import 'package:front_porch_ai/services/chat/session_state.dart';
import 'package:front_porch_ai/services/chat/story_clock.dart';
import 'package:front_porch_ai/services/chat/time_service.dart';
import 'package:front_porch_ai/utils/group_time_seed.dart';

class StoryClockScope {
  const StoryClockScope({required this.session, required this.history, required this.time, required this.clockRunning});

  final ChatSessionState session;
  final SessionHistoryWindow history;
  final TimeService Function() time;

  final bool Function() clockRunning;
}

class StoryClockReader {
  StoryClockReader(this._scope);

  final StoryClockScope _scope;

  List<ChatMessage> get _messages => _scope.session.messages;
  TimeService get _timeService => _scope.time();

  ChatMessage? visibleTipMessage() {
    for (final msg in _messages.reversed) {
      if (msg.isUser || msg.sender == 'System') continue;
      return msg;
    }
    return null;
  }

  bool get _historyClockIncomplete => _scope.history.hasMore || _scope.history.isBackfilling;

  DateTime? greetingClockForResolve() {
    if (_historyClockIncomplete) return null;
    return frozenDetectionGreetingClock(_messages);
  }

  void applyTipClock() {
    if (!_scope.clockRunning()) return;
    final after = resolveVisibleAfter();
    if (after != null) _timeService.applySlotClock(resolved: after);
  }

  DateTime? resolveVisibleAfter({ChatMessage? tip, DateTime? liveClock}) {
    final target = tip ?? visibleTipMessage();
    if (target == null) return null;
    final greetingClock = greetingClockForResolve();
    final clock = liveClock ?? _timeService.clock;
    final idx = _messages.indexWhere((m) => identical(m, target));
    final greetingSlot = idx == 0 && !target.isUser && target.sender != 'System';
    final answered = answeredUserClock(
      _messages,
      idx,
      liveClock: clock,
      startDate: _timeService.startDate,
      greetingClock: greetingClock,
      neighbourStamp: idx > 0 ? _nearestStoredStamp(_messages[idx - 1], greetingClock: greetingClock) : null,
    );
    var slot = target.activeMetadata;
    if (answered != null && slotHasCompletePair(slot) && !slotHasAuthoredClock(slot) && slotClockAfter(slot) == clock) {
      final copy = Map<String, dynamic>.from(slot!);
      copy.remove('story_clock_after');
      copy.remove('story_clock_before');
      slot = copy;
    }
    return resolveSlotAfter(
      slot,
      isTip: true,
      liveClock: clock,
      startDate: _timeService.startDate,
      greetingClock: greetingClock,
      neighbourStamp: _nearestStoredStamp(target, greetingClock: greetingClock),
      answeredUserBefore: answered,
      isGreeting: greetingSlot,
      greetingIsTip: greetingSlot,
    );
  }

  bool backfillLoadedSlotClocks() {
    if (!_scope.clockRunning()) return false;
    if (_historyClockIncomplete) return false;
    return backfillSlotClocks(_messages, liveClock: _timeService.clock, startDate: _timeService.startDate);
  }

  void holdNamedReconcileIfSameMoment() {
    final clock = _timeService.clock;
    for (final msg in _messages) {
      if (msg.isUser || msg.sender == 'System') continue;
      for (final slot in [msg.metadata, ...msg.swipeMetadata]) {
        if (minutesFromTimePassed(slot?['time_passed']) != 0) continue;
        final after = slotClockAfter(slot);
        if (after != null && after == clock) {
          _timeService.holdNamedReconcileExact();
          return;
        }
      }
    }
  }

  bool prefixLeftTheOpening() {
    var sawUser = false;
    for (final m in _messages) {
      if (m.isUser) {
        sawUser = true;
        continue;
      }
      if (sawUser && m.sender != 'System') return true;
    }
    return false;
  }

  DateTime day1OfStoryStart({DateTime? startDate}) {
    var tod = 'morning';
    String? startTime;
    String? cardStart;
    final group = _scope.session.activeGroup;
    if (group != null) {
      final seed = parseGroupTimeSeedOf(group);
      if (seed != null) {
        tod = seed.timeOfDay;
        startTime = seed.storyStartTime;
        cardStart = seed.storyStartDate;
      }
    } else {
      final ext = _scope.session.activeCharacter?.frontPorchExtensions;
      if (ext != null) {
        if (ext.timeOfDay.isNotEmpty) tod = ext.timeOfDay;
        startTime = ext.storyStartTime;
        cardStart = ext.storyStartDate;
      }
    }
    final start = _persistedStoryStart(startDate: startDate, cardStartDate: cardStart);
    return day1OfStart(start, timeOfDay: tod, startTime: startTime);
  }

  DateTime _persistedStoryStart({DateTime? startDate, String? cardStartDate}) {
    if (startDate != null) return StoryClock.dateOnly(startDate);
    final loaded = StoryClock.dateOnly(_timeService.startDate);
    final today = StoryClock.todayAnchor();
    if (loaded != today) return loaded;
    final card = StoryClock.parse(cardStartDate);
    if (card != null) return StoryClock.dateOnly(card);
    return loaded;
  }

  DateTime? _nearestStoredStamp(ChatMessage tip, {DateTime? greetingClock}) {
    if (_historyClockIncomplete) return null;
    final idx = _messages.indexWhere((m) => identical(m, tip));
    final earlierAfter = <int, DateTime>{};
    final laterBefore = <int, DateTime>{};
    for (var i = 0; i < _messages.length; i++) {
      if (i == idx || _messages[i].sender == 'System') continue;
      final slot = clockSlotForResolve(_messages[i]);
      final stamp = resolveSlotAfter(
        slot,
        isTip: false,
        liveClock: _timeService.clock,
        startDate: _timeService.startDate,
        greetingClock: greetingClock,
      );
      if (stamp != null) earlierAfter[i] = stamp;
      final before = slotClockBefore(slot) ?? StoryClock.parse(knownStoryClockBefore(_messages[i]));
      if (before != null) laterBefore[i] = before;
    }
    return directionalNeighbourStamp(index: idx, earlierAfter: earlierAfter, laterBefore: laterBefore);
  }
}
