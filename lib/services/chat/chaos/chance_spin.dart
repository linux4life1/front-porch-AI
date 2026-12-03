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

import 'package:front_porch_ai/services/chat/scene/scene_rng.dart';

const int kChanceWheelSlots = 8;

const double kChanceSlotAngle = 2 * pi / kChanceWheelSlots;

const double kChanceSpinSeconds = 4.2;

const double kChanceSettleSeconds = 0.55;

const double kChanceOvershoot = 0.045;

class ChanceSpinPlan {
  const ChanceSpinPlan({
    required this.seed,
    required this.slot,
    required this.turns,
    required this.within,
    required this.total,
  });

  factory ChanceSpinPlan.draw({required int seed, required int slot}) {
    final rng = Mulberry32(seed);
    final turns = 4 + (rng.next() * 3).floor();
    final within = 0.25 + rng.next() * 0.5;
    final landIn = slot * kChanceSlotAngle + kChanceSlotAngle * within;
    return ChanceSpinPlan(
      seed: seed,
      slot: slot,
      turns: turns,
      within: within,
      total: turns * 2 * pi + (2 * pi - landIn),
    );
  }

  final int seed;
  final int slot;
  final int turns;
  final double within;

  final double total;
}

int chanceSlotUnderPointer(double angle) {
  final tau = 2 * pi;
  final back = (tau - angle % tau) % tau;
  return (back / kChanceSlotAngle).floor() % kChanceWheelSlots;
}

double chanceEaseOut(double t) => 1 - pow(1 - t, 2.5).toDouble();

double chanceAngleAt(ChanceSpinPlan plan, double time) {
  if (time <= kChanceSpinSeconds) {
    return plan.total * chanceEaseOut(time / kChanceSpinSeconds);
  }
  final s = time - kChanceSpinSeconds;
  return plan.total + kChanceOvershoot * exp(-4.5 * s) * sin(14 * s);
}

enum ChanceSpinPhase { idle, windup, fast, slowing, nearMiss, landing, reveal }

class ChanceSpinSim {
  ChanceSpinSim(this.plan);

  final ChanceSpinPlan plan;

  double _time = 0;
  double _angle = 0;
  double _omega = 0;
  double _pointer = 0;
  double _pointerV = 0;
  int _clicks = 0;
  bool _started = false;
  bool _landedFired = false;

  double get time => _time;

  double get angle => _angle;

  double get omega => _omega;

  double get pointer => _pointer;

  int get clicks => _clicks;

  bool get started => _started;

  bool get landed => _started && _time >= kChanceSpinSeconds;

  bool get settled => _started && _time >= kChanceSpinSeconds + kChanceSettleSeconds;

  double get progress => (_time / kChanceSpinSeconds).clamp(0.0, 1.0);

  ChanceSpinPhase get phase {
    if (!_started) return ChanceSpinPhase.idle;
    if (!landed) {
      if (progress < 0.08) return ChanceSpinPhase.windup;
      if (_omega.abs() > 9) return ChanceSpinPhase.fast;
      if (progress < 0.86) return ChanceSpinPhase.slowing;
      return ChanceSpinPhase.nearMiss;
    }
    if (settled) return ChanceSpinPhase.reveal;
    return _time - kChanceSpinSeconds < 0.25 ? ChanceSpinPhase.landing : ChanceSpinPhase.nearMiss;
  }

  void start() => _started = true;

  void jumpToEnd() {
    _started = true;
    _time = kChanceSpinSeconds + kChanceSettleSeconds;
    _angle = plan.total;
    _omega = 0;
    _pointer = 0;
    _pointerV = 0;
    _landedFired = true;
  }

  bool step(double dt) {
    if (!_started || dt <= 0) return false;
    final prev = _angle;
    _time += dt;
    _angle = chanceAngleAt(plan, _time);
    _omega = (_angle - prev) / dt;

    final crossed = (_angle / kChanceSlotAngle).floor() - (prev / kChanceSlotAngle).floor();
    if (crossed > 0) {
      _pointer -= (0.25 + _omega.abs() * 0.045).clamp(0.3, 0.95);
      _clicks += crossed;
    }
    const k = 260.0, c = 14.0;
    final ds = min(dt, 0.1);
    _pointerV += (-k * _pointer - c * _pointerV) * ds;
    _pointer += _pointerV * ds;
    _pointer = _pointer.clamp(-1.1, 0.4);
    if (!landed && progress > 0.86) _pointer += sin(_time * 90) * 0.01;

    if (landed && !_landedFired) {
      _landedFired = true;
      return true;
    }
    return false;
  }
}
