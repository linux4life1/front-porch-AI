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

import 'package:flutter/foundation.dart' show immutable;

import 'mood_physics.dart';
import 'needs_simulation.dart';

const Map<int, double> kMoodStrengthByRank = {1: 0.3, 2: 0.55, 3: 0.85};

const double kMoodHoldEase = 0.08;
const double kMoodHoldFloor = 0.6;
const double kMoodStrengthMax = 1.2;

const int kNeedThrobAt = NeedsSimulation.needCriticalThreshold;
const int kNeedHammerAt = 10;

const int kTrustHeavyFrom = 40;
const int kTrustBrokenBelow = -10;

double moodStrength({required MoodTone? tone, required int rank, required int held, required double drama}) {
  if (tone == null) return 0;
  final base = kMoodStrengthByRank[rank.clamp(1, 3)]!;
  final ease = (1 / (1 + held * kMoodHoldEase)).clamp(kMoodHoldFloor, 1.0);
  return (base * drama * ease).clamp(0.0, kMoodStrengthMax);
}

@immutable
class MoodAtmosphere {
  const MoodAtmosphere({
    required this.tone,
    required this.rank,
    required this.held,
    required this.strength,
    this.label = '',
  });

  factory MoodAtmosphere.of(MoodState mood, {required double drama}) {
    final tone = mood.isNeutral ? null : moodToneOf(mood.label);
    final rank = mood.intensityRank == 0 ? 1 : mood.intensityRank;
    return MoodAtmosphere(
      tone: tone,
      rank: rank,
      held: mood.held,
      strength: moodStrength(tone: tone, rank: rank, held: mood.held, drama: drama),
      label: mood.isNeutral ? '' : mood.label.trim().toLowerCase(),
    );
  }

  static const MoodAtmosphere none = MoodAtmosphere(tone: null, rank: 0, held: 0, strength: 0);

  final MoodTone? tone;
  final int rank;
  final int held;
  final double strength;
  final String label;

  bool get isOn => tone != null && strength > 0;

  @override
  bool operator ==(Object other) =>
      other is MoodAtmosphere &&
      other.tone == tone &&
      other.rank == rank &&
      other.held == held &&
      other.strength == strength &&
      other.label == label;

  @override
  int get hashCode => Object.hash(tone, rank, held, strength, label);
}

typedef NeedTrouble = ({bool low, bool critical, bool inverted});

NeedTrouble needTrouble({required String need, required int level, required bool enjoysLowHygiene}) {
  final inverted = need.toLowerCase() == 'hygiene' && enjoysLowHygiene;
  if (inverted) {
    return (low: level >= 100 - kNeedThrobAt, critical: level > 100 - kNeedHammerAt, inverted: true);
  }
  return (low: level <= kNeedThrobAt, critical: level < kNeedHammerAt, inverted: false);
}

bool anyNeedInTrouble(Map<String, int> needs, {required bool enjoysLowHygiene}) {
  for (final e in needs.entries) {
    if (needTrouble(need: e.key, level: e.value, enjoysLowHygiene: enjoysLowHygiene).low) {
      return true;
    }
  }
  return false;
}

String? firstNeedInTrouble(Map<String, int> needs, {required bool enjoysLowHygiene}) {
  for (final e in needs.entries) {
    if (needTrouble(need: e.key, level: e.value, enjoysLowHygiene: enjoysLowHygiene).low) {
      return e.key;
    }
  }
  return null;
}

enum MoodRingWeight { heavy, settled, broken }

MoodRingWeight ringWeightForTrust(int trust) => trust >= kTrustHeavyFrom
    ? MoodRingWeight.heavy
    : trust >= kTrustBrokenBelow
    ? MoodRingWeight.settled
    : MoodRingWeight.broken;

({double share, bool warm}) bondHalo(int bond) => (share: (bond.abs() / 100).clamp(0.0, 1.0), warm: bond >= 0);
