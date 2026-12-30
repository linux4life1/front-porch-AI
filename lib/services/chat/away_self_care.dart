// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import 'body_clock.dart';
import 'needs_wear.dart';

/// One ongoing activity and bounded recent outcomes.
/// Needs remain authoritative. No model call or real-wall-clock time.
class AwayCare {
  const AwayCare({this.kind, this.elapsed = 0, this.recent = const []});
  final String? kind;
  final int elapsed;
  final List<String> recent;

  static const durations = {'bladder': 5, 'hunger': 25, 'hygiene': 15, 'energy': 60};
  static const recovery = {'bladder': 65, 'hunger': 45, 'hygiene': 45, 'energy': 35};
  static const labels = {
    'bladder': 'used the bathroom',
    'hunger': 'ate a meal',
    'hygiene': 'washed up',
    'energy': 'rested',
  };
  static const thresholds = {'bladder': 45, 'hunger': 50, 'hygiene': 45, 'energy': 40};
  static const int maxRecent = 6;

  static AwayCare from(Object? value) {
    if (value is! Map) return const AwayCare();
    final kind = value['kind'];
    final elapsed = value['elapsed'];
    final recent = value['recent'];
    final active = kind is String && durations.containsKey(kind) ? kind : null;
    return AwayCare(
      kind: active,
      elapsed: active != null && elapsed is int ? elapsed.clamp(0, durations[active]! - 1) : 0,
      recent: recent is List
          ? recent.whereType<String>().toList().reversed.take(maxRecent).toList().reversed.toList()
          : const [],
    );
  }

  Map<String, dynamic> toJson() => {if (kind != null) 'kind': kind, 'elapsed': elapsed, 'recent': recent};

  List<String> _withOutcome(String event) => [...recent, event].reversed.take(maxRecent).toList().reversed.toList();

  AwayCare interrupt(DateTime at) {
    if (kind == null) return this;
    final activity = kind == 'energy'
        ? 'Rest ended early after $elapsed minutes; only that amount of rest occurred.'
        : 'Self-care (${labels[kind]}) was interrupted after $elapsed minutes, before completion.';
    return AwayCare(recent: _withOutcome('${at.toIso8601String()}: $activity'));
  }

  String get prompt => recent.isEmpty && kind == null
      ? ''
      : [
          '[Your own recent off-screen experiences; not statements about other characters]',
          ...recent,
          if (kind != null) 'Activity in progress: ${labels[kind]} ($elapsed of ${durations[kind]} story minutes).',
          '',
        ].join('\n');
}

typedef AwayCareResult = ({Map<String, int> bars, Map<String, double> carry, AwayCare care});

/// Minute-sized integration keeps threshold crossing and partial sleep
/// deterministic even when a beat is split into several shorter beats.
AwayCareResult advanceAwayCare({
  required AwayCare care,
  required Map<String, int> current,
  required Map<String, double> carry,
  required List<String> enabled,
  required BodyPace pace,
  required DateTime end,
  required int minutes,
  bool enjoysLowHygiene = false,
}) {
  final bars = Map<String, int>.of(current);
  var state = care;
  var fractional = Map<String, double>.of(carry);
  final on = enabled.toSet();
  // Ordinary chat beats are at most 180 minutes. Long timeline skips retain
  // existing lived-skip semantics in the caller, not invented detailed life.
  final span = math.min(minutes, 180);
  for (var i = 0; i < span; i++) {
    final now = end.subtract(Duration(minutes: span - i - 1));
    final wear = needsWearForSpan(minutes: 1, pace: pace, on: on, carry: fractional);
    fractional = wear.carry;
    for (final entry in wear.points.entries) {
      final before = bars[entry.key];
      if (before != null) {
        bars[entry.key] = wornBar(need: entry.key, current: before, drop: entry.value, offScreen: false);
      }
    }
    if (state.kind != null && !on.contains(state.kind)) state = state.interrupt(now);
    if (state.kind == null) {
      String? next;
      double urgency = -1;
      for (final entry in AwayCare.thresholds.entries) {
        final value = bars[entry.key];
        if (value == null ||
            !on.contains(entry.key) ||
            value > entry.value ||
            (entry.key == 'hygiene' && enjoysLowHygiene)) {
          continue;
        }
        final score = (entry.value - value) / entry.value;
        if (score > urgency) {
          urgency = score;
          next = entry.key;
        }
      }
      if (next != null) state = AwayCare(kind: next, recent: state.recent);
    }
    final kind = state.kind;
    if (kind == null) continue;
    final elapsed = state.elapsed + 1;
    final duration = AwayCare.durations[kind]!;
    final gain = AwayCare.recovery[kind]!;
    // Sleep accumulates. Meal, washing and bathroom complete as one effect.
    if (kind == 'energy') {
      final increment = (gain * elapsed ~/ duration) - (gain * state.elapsed ~/ duration);
      bars[kind] = ((bars[kind] ?? 0) + increment).clamp(0, 100);
    }
    if (elapsed >= duration) {
      if (kind != 'energy') bars[kind] = ((bars[kind] ?? 0) + gain).clamp(0, 100);
      state = AwayCare(
        recent: state._withOutcome('${now.toIso8601String()}: ${AwayCare.labels[kind]} ($duration minutes).'),
      );
    } else {
      state = AwayCare(kind: kind, elapsed: elapsed, recent: state.recent);
    }
  }
  return (bars: bars, carry: fractional, care: state);
}
