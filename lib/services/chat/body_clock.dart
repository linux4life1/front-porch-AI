// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Pace scales scene drops only. There is no clock tax.

enum BodyPace {
  sloth,
  normal,
  fast;

  static BodyPace parse(String? raw) {
    for (final pace in BodyPace.values) {
      if (pace.name == raw) return pace;
    }
    return BodyPace.normal;
  }
}

List<String> needsThatAreOn(List<String> all, List<String> off) {
  if (off.isEmpty) return all;
  return [
    for (final key in all)
      if (!off.contains(key)) key,
  ];
}

Map<String, int> visibleNeeds(Map<String, int> vector, List<String> off) {
  if (off.isEmpty) return vector;
  return {
    for (final entry in vector.entries)
      if (!off.contains(entry.key)) entry.key: entry.value,
  };
}

bool needsSimAfterHydrate({required bool sessionEnabled, required bool cardEnabled, required bool hasSavedVector, required bool isGroup}) {
  if (sessionEnabled) return true;
  if (hasSavedVector) return false;
  if (isGroup) return false;
  return cardEnabled;
}

int paceScaledDrop(int delta, BodyPace pace) {
  if (delta >= 0) return delta;
  return switch (pace) {
    BodyPace.sloth => (delta * 2) ~/ 3,
    BodyPace.normal => delta,
    BodyPace.fast => (delta * 4) ~/ 3,
  };
}

void scaleNegativeDrops(Map<String, int> deltas, BodyPace pace) {
  if (pace == BodyPace.normal) return;
  for (final key in deltas.keys.toList()) {
    deltas[key] = paceScaledDrop(deltas[key]!, pace);
  }
}

int clampSceneDrop({required int current, required int delta}) {
  if (delta >= 0 || current <= 0) return delta;
  final floor = current - 1;
  if (-delta > floor) return -floor;
  return delta;
}

const int kLongSkipMinutes = 24 * 60;

const String kLongSkipMinutesMeta = 'long_skip_minutes';

const String kSkipMinutesMeta = 'skip_minutes';

const String kSkipSleptMeta = 'skip_slept';

const int kRestedSleepMinutes = 4 * 60;

Map<String, dynamic>? liteSkipMetadata(String skip, Map<String, dynamic>? pending) {
  final kept = <String, dynamic>{
    if (skip.isNotEmpty) 'time_skip_to': skip,
    for (final key in const [kLongSkipMinutesMeta, kSkipMinutesMeta, kSkipSleptMeta, kNeedsPreWearByMember, kNeedsPreWearCarryByMember, kNeedsWornByMember, kAwayCareBefore, kAwayCareAfter])
      key: ?pending?[key],
  };
  return kept.isEmpty || (skip.isEmpty && pending?[kNeedsWornByMember] == null) ? null : kept;
}

String? needsSpanForBeat({required int minutes, required bool nextMorning, required bool isSkip, String? skipDestination}) {
  if (nextMorning) return 'Next morning';
  if (isSkip) {
    final dest = skipDestination?.trim();
    if (dest == null || dest.isEmpty) return null;
    return dest;
  }
  return timePassedLabel(minutes: minutes, nextMorning: false, isSkip: false);
}

String needsBeatNote(String? span, {bool nextMorning = false, bool longSkip = false, bool rested = false}) {
  final text = span?.trim() ?? '';
  const events =
      'Score only what the scene itself did: a meal, a snack, a drink, the '
      'bathroom, a wash, a nap, sleep, exertion, sex, a mess, closeness. '
      'Describing how they feel right now is not an event. A quiet reply '
      'is all zeros.';
  if (longSkip) {
    return 'THIS BEAT skipped ahead to $text. The days in between were '
        'lived off-screen, eating, sleeping and washing as usual, and the '
        'body is already back at its everyday level. Do not restore sleep '
        'or the bathroom for the skip. $events';
  }
  if (rested) {
    return 'THIS BEAT was a night slept through. Time has been charged for '
        'it, and they already woke rested: energy and the morning bathroom '
        'are restored. Do not restore them again. $events';
  }
  if (text.isEmpty || text == 'same moment') {
    return 'This beat is the same moment. Time charged nothing. $events';
  }
  if (nextMorning || text == 'Next morning') {
    return 'THIS BEAT crossed a night and time has already been charged '
        'for it. Did they sleep? If the scene shows or implies it, restore '
        'energy (+60 to +100) and the morning bathroom (bladder +60 to '
        '+100). If they stayed up, leave energy where the time left it. '
        '$events';
  }
  if (minutesFromTimePassed(text) != null) {
    return 'THIS BEAT lasted $text and time has already been charged for '
        'it: hunger, bladder and energy have moved. $events';
  }
  return 'THIS BEAT skipped to $text and time has already been charged for '
      'it. If the skip crossed a night, ask whether they slept: if the scene '
      'shows or implies it, restore energy and the morning bathroom; if '
      'they stayed up, leave energy where the time left it. A meal, a drink '
      'or a bathroom during the skip that the scene mentions is an event. '
      '$events';
}

String? timePassedLabel({required int minutes, required bool nextMorning, required bool isSkip}) {
  if (isSkip) return null;
  if (nextMorning) return 'Next morning';
  if (minutes < 1) return 'same moment';
  if (minutes < 60) return '$minutes min';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  if (rest == 0) return hours == 1 ? '1 hr' : '$hours hr';
  return '$hours hr $rest min';
}

int? minutesFromTimePassed(Object? raw) {
  if (raw is! String) return null;
  final text = raw.trim();
  if (text.isEmpty) return null;
  if (text == 'same moment') return 0;
  if (text == 'Next morning') return null;
  final hrMin = RegExp(r'^(\d+)\s*hr(?:\s+(\d+)\s*min)?$').firstMatch(text);
  if (hrMin != null) {
    final hours = int.parse(hrMin.group(1)!);
    final mins = int.parse(hrMin.group(2) ?? '0');
    return hours * 60 + mins;
  }
  final mins = RegExp(r'^(\d+)\s*min$').firstMatch(text);
  if (mins != null) return int.parse(mins.group(1)!);
  return null;
}

int? minutesRecordedForClockRewind(Map<String, dynamic>? meta) {
  if (meta == null) return null;
  return minutesFromTimePassed(meta['time_passed']);
}

const String kNeedsUnaffectedMeta = 'needs_unaffected';

const String kNeedsUnaffectedLabel = 'No needs affected';

const String kNeedsPreWearByMember = 'needs_pre_wear_by_member';

const String kNeedsWornByMember = 'needs_worn_by_member';
const String kAwayCareBefore = 'pov_away_care_before';
const String kAwayCareAfter = 'pov_away_care_after';

const String kNeedsPreWearCarryByMember = 'needs_pre_wear_carry_by_member';

Map<String, Map<String, int>> presentBodiesForReplay({required Map<String, Map<String, int>> before, required Map<String, Map<String, int>> worn}) {
  if (worn.isEmpty && before.isEmpty) return const {};
  return {for (final id in before.keys) id: Map<String, int>.from(before[id]!)};
}

Map<String, Map<String, int>> refundCoPresentWear({
  required Map<String, Map<String, int>> captured,
  required Map<String, Map<String, int>> preWear,
  required Map<String, Map<String, int>> worn,
  String? skipId,
}) {
  final out = <String, Map<String, int>>{};
  for (final id in preWear.keys) {
    if (id == skipId) continue;
    final pre = preWear[id];
    final post = worn[id];
    final base = captured[id];
    if (pre == null || post == null || base == null) continue;
    final next = Map<String, int>.from(base);
    var changed = false;
    for (final key in post.keys) {
      if (!next.containsKey(key)) continue;
      final delta = post[key]! - (pre[key] ?? post[key]!);
      if (delta == 0) continue;
      next[key] = (next[key]! - delta).clamp(0, 100);
      changed = true;
    }
    if (changed) out[id] = next;
  }
  return out;
}

Map<String, Map<String, double>> presentCarriesFromMeta(Object? raw) {
  if (raw is! Map) return const {};
  final out = <String, Map<String, double>>{};
  for (final entry in raw.entries) {
    final body = entry.value;
    if (body is! Map) continue;
    out[entry.key.toString()] = {
      for (final need in body.entries)
        if (need.value is num) need.key.toString(): (need.value as num).toDouble(),
    };
  }
  return out;
}

Map<String, Map<String, int>> presentBodiesFromMeta(Object? raw) {
  if (raw is! Map) return const {};
  final out = <String, Map<String, int>>{};
  for (final entry in raw.entries) {
    final body = entry.value;
    if (body is! Map) continue;
    out[entry.key.toString()] = {
      for (final need in body.entries)
        if (need.value is num) need.key.toString(): (need.value as num).toInt(),
    };
  }
  return out;
}
