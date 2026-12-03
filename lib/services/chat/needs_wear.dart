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

const Map<String, int> needsWearPerHour = {'hunger': 6, 'bladder': 15, 'energy': 5};

const Map<String, int> needsTickPerReply = {'hunger': 2, 'bladder': 3, 'energy': 3};

const Map<String, int> needsSkipFloors = {'hunger': 45, 'bladder': 60, 'energy': 25};

const int needsWearStopsAt = 1;

const int needsRestedLevel = 75;

Map<String, int> restedBars({
  required Map<String, int> current,
  required Map<String, int> everyday,
  required List<String> on,
}) {
  final next = Map<String, int>.from(current);
  for (final need in const ['energy', 'bladder']) {
    final now = next[need];
    if (!on.contains(need) || now == null) continue;
    final level = everyday[need] ?? 0;
    final rested = level > needsRestedLevel ? level : needsRestedLevel;
    if (now < rested) next[need] = rested.clamp(0, 100);
  }
  return next;
}

Map<String, int> livedSkipBars({
  required Map<String, int> current,
  required Map<String, int> everyday,
  required List<String> on,
  bool enjoysLowHygiene = false,
}) {
  final next = Map<String, int>.from(current);
  for (final need in on) {
    final level = everyday[need];
    final now = next[need];
    if (level == null || now == null) continue;
    if (need == 'hygiene' && enjoysLowHygiene) {
      next[need] = level < now ? level.clamp(0, 100) : now;
      continue;
    }
    final floor = needsSkipFloors[need] ?? 0;
    next[need] = (level < floor ? floor : level).clamp(0, 100);
  }
  return next;
}

const int needsCrisisBandTop = 10;

const String kNeedsWearCarryKey = 'wear_carry';

const String kNeedsPreTurnCarry = 'needs_pre_turn_carry';

Map<String, double> wearCarryFrom(Map<dynamic, dynamic> raw) => {
  for (final e in raw.entries)
    if (e.value is num) e.key.toString(): (e.value as num).toDouble(),
};

class NeedsWear {
  const NeedsWear({required this.points, required this.carry});

  final Map<String, int> points;

  final Map<String, double> carry;

  bool get isEmpty => points.values.every((p) => p == 0);
}

NeedsWear needsWearForSpan({
  required int minutes,
  required BodyPace pace,
  required Iterable<String> on,
  Map<String, double> carry = const {},
}) {
  final points = <String, int>{};
  final nextCarry = Map<String, double>.from(carry);
  if (minutes <= 0) return NeedsWear(points: points, carry: nextCarry);
  final factor = switch (pace) {
    BodyPace.sloth => 2 / 3,
    BodyPace.normal => 1.0,
    BodyPace.fast => 4 / 3,
  };
  for (final need in on) {
    final rate = needsWearPerHour[need];
    if (rate == null) continue;
    final owed = (carry[need] ?? 0) + minutes / 60 * rate * factor;
    final whole = owed.floor();
    points[need] = whole;
    nextCarry[need] = owed - whole;
  }
  return NeedsWear(points: points, carry: nextCarry);
}

int wornBar({required String need, required int current, required int drop, required bool offScreen}) {
  if (drop <= 0 || current <= 0) return current;
  if (offScreen) {
    final floor = needsSkipFloors[need] ?? 0;
    if (current <= floor) return current;
    return (current - drop).clamp(floor, current);
  }
  final stop = current <= needsCrisisBandTop ? 0 : needsWearStopsAt;
  return (current - drop).clamp(stop, current);
}
