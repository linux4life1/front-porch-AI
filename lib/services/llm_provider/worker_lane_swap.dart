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

import 'package:front_porch_ai/services/remote_reachability.dart';
import 'package:front_porch_ai/services/worker_gpu_swap.dart';

class WorkerLaneSwap {
  WorkerLaneSwap({required this.pairSupported, required this.build});

  final bool Function() pairSupported;

  final GpuSwapOccupancy? Function() build;

  GpuSwapOccupancy? swap;

  GpuSwapOccupancy? override;

  GpuSwapOccupancy? _held;
  int? _heldPins;
  bool _dirty = false;

  GpuSwapOccupancy? get current => _held ?? override ?? swap;

  bool get available {
    if (override != null) return true;
    if (runningUnderFlutterTestBinding() || kSkipRemoteAutoPing) {
      return false;
    }
    return pairSupported();
  }

  Future<T> withLane<T>(Future<T> Function() work) {
    final occupancy = occupancyForLane();
    if (occupancy == null) return work();
    _pinHeld(occupancy);
    return occupancy.hold(work).whenComplete(() {
      _releaseHeldIfIdle(occupancy);
    });
  }

  Future<void> open() async {
    final occupancy = occupancyForLane();
    if (occupancy == null) return;
    _pinHeld(occupancy);
    try {
      await occupancy.open();
    } catch (_) {
      _releaseHeldIfIdle(occupancy);
      rethrow;
    }
  }

  Future<void> close() async {
    final occupancy = occupancyForLane();
    if (occupancy == null) return;
    try {
      await occupancy.close();
    } finally {
      _releaseHeldIfIdle(occupancy);
    }
  }

  bool get isHeld => _held?.isHeld ?? override?.isHeld ?? swap?.isHeld ?? false;

  bool get isBusy => occupancyForLane()?.isBusy ?? false;

  bool get readyForAutoPing {
    final occ = occupancyForLane();
    if (occ == null || occ.sameResident) return true;
    if (occ.isBusy || occ.speechHeld) return false;
    return occ.mouthDown;
  }

  Future<void> waitForIdle({bool pinSpeech = false}) async {
    while (isHeld) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    final occupancy = current;
    if (pinSpeech) occupancy?.beginSpeech();
    try {
      if (occupancy != null) await occupancy.ensureMouth();
    } catch (_) {
      if (pinSpeech) occupancy?.endSpeech();
      rethrow;
    }
    if (!pinSpeech) _dropHeldIfMouthUp();
  }

  void endMouthSpeech() => current?.endSpeech();

  GpuSwapOccupancy? occupancyForLane() {
    final held = _held;
    if (held != null) return held;
    final injected = override;
    if (injected != null) return injected;
    if (!available) return null;
    if (!pairSupported()) return null;
    return swap ?? rebuild();
  }

  GpuSwapOccupancy? rebuild() {
    final live = swap;
    final held = _held;
    if (held != null || (_heldPins ?? 0) > 0 || (live != null && (live.isHeld || live.mouthDown || live.isBusy))) {
      _dirty = true;
      return held ?? live;
    }
    if (!pairSupported()) {
      swap = null;
      return null;
    }
    return swap = build();
  }

  void _pinHeld(GpuSwapOccupancy occupancy) {
    _held ??= occupancy;
    _heldPins = (_heldPins ?? 0) + 1;
  }

  void _releaseHeldIfIdle(GpuSwapOccupancy occupancy) {
    if (!identical(_held, occupancy)) return;
    final pins = (_heldPins ?? 1) - 1;
    if (pins > 0) {
      _heldPins = pins;
      return;
    }
    _heldPins = null;
    if (occupancy.mouthDown || occupancy.isBusy) {
      swap = occupancy;
      return;
    }
    _held = null;
    _rebuildIfDirty();
  }

  void _dropHeldIfMouthUp() {
    final held = _held;
    if (held == null || held.isHeld || held.mouthDown || held.isBusy) return;
    _held = null;
    _heldPins = null;
    _rebuildIfDirty();
  }

  void _rebuildIfDirty() {
    if (!_dirty) return;
    _dirty = false;
    rebuild();
  }
}
