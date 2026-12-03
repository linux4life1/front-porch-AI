// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One resolver for every slot. The ladder is the contract. Live is
// never a real stamp. History never reads live except tip TOD at
// step 4. A tip (including greeting-as-tip) with nothing stored
// takes live above its own before (clamp is the floor). A history
// greeting with nothing takes the next neighbour's before, else
// Day 1 of the start. A later neighbour contributes its before;
// an earlier neighbour its after. Inverted stored pairs clamp to
// own before. The clamp is last and global.

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/body_clock.dart';
import 'package:front_porch_ai/services/chat/story_clock.dart';

DateTime? slotClockAfter(Map<String, dynamic>? slot) => StoryClock.parse(slot?['story_clock_after'] as String?);

DateTime? slotClockBefore(Map<String, dynamic>? slot) => StoryClock.parse(slot?['story_clock_before'] as String?);

bool slotHasCompletePair(Map<String, dynamic>? slot) => slotClockBefore(slot) != null && slotClockAfter(slot) != null;

bool slotIsWriterPair(Map<String, dynamic>? slot) {
  if (slot == null) return false;
  if (slot['clock_from_writer'] == true) return true;
  if ((slot['time_passed'] as String?)?.isNotEmpty == true) return true;
  if (slot['time_nudged'] == true) return true;
  if ((slot['time_skip_to'] as String?)?.isNotEmpty == true) return true;
  return false;
}

bool slotPairIsInverted(Map<String, dynamic>? slot) {
  final after = slotClockAfter(slot);
  final before = slotClockBefore(slot);
  return after != null && before != null && after.isBefore(before);
}

bool slotHasAuthoredClock(Map<String, dynamic>? slot) {
  if (slotSnapClock(slot) != null) return true;
  if ((slot?['time_passed'] as String?)?.isNotEmpty == true) return true;
  if (slot?['time_nudged'] == true) return true;
  if (slot?['clock_from_day_count'] == true) return true;
  final dc = slotDayCount(slot);
  return dc != null && dc > 1;
}

DateTime? slotSnapClock(Map<String, dynamic>? slot) {
  final raw = slot?['realism_state'];
  if (raw is! Map) return null;
  return StoryClock.parse(raw['storyClock'] as String?);
}

int? slotDayCount(Map<String, dynamic>? slot) {
  if (slot == null) return null;
  final rs = slot['realism_state'];
  if (rs is Map && rs['dayCount'] is num) {
    return (rs['dayCount'] as num).toInt();
  }
  final top = slot['story_day'];
  if (top is num) return top.toInt();
  return null;
}

String? slotTimeOfDay(Map<String, dynamic>? slot) {
  if (slot == null) return null;
  final rs = slot['realism_state'];
  if (rs is Map && rs['timeOfDay'] is String) {
    final tod = rs['timeOfDay'] as String;
    if (tod.isNotEmpty) return tod;
  }
  final top = slot['timeOfDay'] ?? slot['time_of_day'];
  if (top is String && top.isNotEmpty) return top;
  return null;
}

DateTime? dayCountTodClock({required bool isTip, required DateTime liveClock, DateTime? neighbourStamp}) {
  if (neighbourStamp != null) return neighbourStamp;
  if (isTip) return liveClock;
  return null;
}

DateTime dayCountClock({required int dayCount, required DateTime startDate, String? timeOfDay, DateTime? liveClock}) {
  final day = dayCount.clamp(1, 9999);
  final date = StoryClock.dateOnly(startDate).add(Duration(days: day - 1));
  if (timeOfDay != null && timeOfDay.isNotEmpty) {
    return StoryClock.representativeTime(date, timeOfDay);
  }
  if (liveClock != null) {
    return DateTime.utc(date.year, date.month, date.day, liveClock.hour, liveClock.minute);
  }
  return StoryClock.representativeTime(date, 'morning');
}

DateTime day1OfStart(DateTime startDate, {String timeOfDay = 'morning', String? startTime}) {
  final date = StoryClock.dateOnly(startDate);
  final hhmm = StoryClock.parseHHMM(startTime);
  if (hhmm != null) {
    return DateTime.utc(date.year, date.month, date.day, hhmm.$1, hhmm.$2);
  }
  return StoryClock.representativeTime(date, timeOfDay);
}

DateTime chipDerivedBefore({required DateTime after, required int minutes, required DateTime startDate}) {
  final raw = after.subtract(Duration(minutes: minutes));
  final floor = StoryClock.dateOnly(startDate);
  return raw.isBefore(floor) ? floor : raw;
}

bool slotBeforeIsChipDerived(Map<String, dynamic>? slot, {required DateTime startDate}) {
  if (slot?['clock_from_writer'] == true) return false;
  final before = slotClockBefore(slot);
  final after = slotClockAfter(slot);
  final mins = minutesRecordedForClockRewind(slot);
  if (before == null || after == null || mins == null || mins <= 0) {
    return false;
  }
  final raw = after.subtract(Duration(minutes: mins));
  final floored = chipDerivedBefore(after: after, minutes: mins, startDate: startDate);
  return before == raw || before == floored;
}

bool slotDerivedAfterIsStale(Map<String, dynamic>? slot, DateTime keptAfter, {DateTime? startDate}) {
  if (startDate == null) return false;
  final dc = slotDayCount(slot);
  if (dc == null || dc <= 1) return false;
  final expected = StoryClock.dateOnly(startDate).add(Duration(days: dc - 1));
  if (StoryClock.dateOnly(keptAfter) == expected) return false;
  if (slot?['clock_from_day_count'] == true) return true;
  if (slot?['time_nudged'] == true) return false;
  if ((slot?['time_passed'] as String?)?.isNotEmpty == true) return false;
  if (slotSnapClock(slot) != null) return false;
  return true;
}

bool slotSnapIsFrozen(DateTime clock, {DateTime? greetingClock, DateTime? knownBefore}) {
  if (greetingClock == null || clock != greetingClock) return false;
  if (knownBefore != null && clock.isAfter(knownBefore)) return false;
  return true;
}

DateTime? directionalNeighbourStamp({
  required int index,
  required Map<int, DateTime> earlierAfter,
  required Map<int, DateTime> laterBefore,
}) {
  DateTime? earlier;
  var earlierDist = 1 << 30;
  DateTime? later;
  var laterDist = 1 << 30;
  for (final e in earlierAfter.entries) {
    if (e.key >= index) continue;
    final dist = index - e.key;
    if (dist < earlierDist) {
      earlierDist = dist;
      earlier = e.value;
    }
  }
  for (final e in laterBefore.entries) {
    if (e.key <= index) continue;
    final dist = e.key - index;
    if (dist < laterDist) {
      laterDist = dist;
      later = e.value;
    }
  }
  return earlier ?? later;
}

DateTime? resolveSlotAfter(
  Map<String, dynamic>? slot, {
  required bool isTip,
  required DateTime liveClock,
  DateTime? startDate,
  DateTime? greetingClock,
  DateTime? neighbourStamp,
  DateTime? answeredUserBefore,
  bool isGreeting = false,
  bool greetingIsTip = false,
}) {
  final before = slotClockBefore(slot) ?? answeredUserBefore;
  final start = startDate ?? StoryClock.dateOnly(liveClock);
  DateTime? hit;
  final keptAfter = slotClockAfter(slot);
  if (keptAfter != null) {
    hit = keptAfter;
  } else {
    final mins = minutesRecordedForClockRewind(slot);
    if (before != null && mins != null && mins > 0) {
      hit = before.add(Duration(minutes: mins));
    } else {
      final snap = slotSnapClock(slot);
      if (snap != null && !slotSnapIsFrozen(snap, greetingClock: greetingClock, knownBefore: before)) {
        hit = snap;
      } else {
        final dc = slotDayCount(slot);
        if (dc != null && dc > 1) {
          hit = dayCountClock(
            dayCount: dc,
            startDate: start,
            timeOfDay: slotTimeOfDay(slot),
            liveClock: dayCountTodClock(isTip: isTip, liveClock: liveClock, neighbourStamp: neighbourStamp),
          );
        } else if (isTip || greetingIsTip) {
          hit = liveClock;
        } else if (before != null) {
          hit = before;
        } else if (neighbourStamp != null) {
          hit = neighbourStamp;
        } else if (isGreeting) {
          hit = day1OfStart(start);
        }
      }
    }
  }
  if (hit != null && before != null && hit.isBefore(before)) return before;
  return hit;
}

DateTime? answeredUserClock(
  List<ChatMessage> messages,
  int botIndex, {
  required DateTime liveClock,
  DateTime? startDate,
  DateTime? greetingClock,
  DateTime? neighbourStamp,
}) {
  if (botIndex <= 0 || botIndex >= messages.length) return null;
  final prev = messages[botIndex - 1];
  if (!prev.isUser) return null;
  final slot = prev.activeMetadata ?? prev.metadata;
  if (slot == null) return null;
  if (!slotHasAuthoredClock(slot) && slotClockBefore(slot) == null && slotClockAfter(slot) == null) {
    return null;
  }
  return resolveSlotAfter(
    slot,
    isTip: false,
    liveClock: liveClock,
    startDate: startDate,
    greetingClock: greetingClock,
    neighbourStamp: neighbourStamp,
  );
}

bool slotHasStoredClockData(Map<String, dynamic>? slot, {DateTime? greetingClock}) {
  return resolveSlotAfter(slot, isTip: false, liveClock: DateTime.utc(1970), greetingClock: greetingClock) != null;
}

Map<String, dynamic>? clockSlotForResolve(ChatMessage msg) {
  final active = msg.activeMetadata;
  if (slotHasAuthoredClock(active)) return active;
  final meta = msg.metadata;
  if (meta != null && (slotHasAuthoredClock(meta) || slotHasStoredClockData(meta) && !slotHasCompletePair(active))) {
    return meta;
  }
  if (slotHasCompletePair(active) && !slotHasAuthoredClock(active)) {
    final copy = Map<String, dynamic>.from(active!);
    copy.remove('story_clock_after');
    copy.remove('story_clock_before');
    if (meta != null) {
      if (meta['story_day'] != null) copy['story_day'] = meta['story_day'];
      if (meta['realism_state'] is Map && copy['realism_state'] is! Map) {
        copy['realism_state'] = meta['realism_state'];
      }
    }
    return copy;
  }
  return active ?? meta;
}
