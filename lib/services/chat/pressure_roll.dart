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

import 'dart:math';

class PressureRoll {
  PressureRoll._();

  static const int rollScale = 100;

  static PressureRollTick tick({
    required int base,
    required int growthMin,
    required int growthMax,
    required int pressureCap,
    required int chanceCap,
    required int pressure,
    required int cooldown,
    required Random random,
    int chancePercent = 100,
  }) {
    if (cooldown > 0) {
      return PressureRollTick(fired: false, pressure: pressure, cooldown: cooldown - 1);
    }
    final growth = growthMin == growthMax ? growthMin : growthMin + random.nextInt(growthMax - growthMin + 1);
    final newPressure = (pressure + growth).clamp(0, pressureCap);
    final capped = (base + newPressure).clamp(0, chanceCap);
    final chance = chancePercent == 100 ? capped : capped * chancePercent.clamp(0, 100) ~/ 100;
    final roll = random.nextInt(rollScale);
    return PressureRollTick(fired: roll < chance, pressure: newPressure, cooldown: 0, roll: roll);
  }

  static int cooldownAfterFire({required int min, required int max, required Random random}) {
    if (min == max) return min;
    return min + random.nextInt(max - min + 1);
  }
}

class PressureRollTick {
  const PressureRollTick({required this.fired, required this.pressure, required this.cooldown, this.roll});

  final bool fired;

  final int pressure;

  final int cooldown;

  final int? roll;
}
