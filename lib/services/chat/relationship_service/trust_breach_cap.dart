// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The per-breach long-term loss cap state machine (spec 4.7 R4), pure:
// one level of long-term trust protected per armed breach, a step-down
// window so repeat betrayals protect less, hostility and short-term
// recovery as release valves. The caller owns the four ints (scalars or a
// group slot) and syncs them in and out.

import 'dart:math' as math;

import 'trust_ladder.dart';

class TrustBreachCap {
  /// 0 = no active episode; else the protected level p >= 1. While an episode
  /// is active, negative accrual steps may not push long-term below
  /// floorOf(capLevel - 1).
  int capLevel = 0;

  /// The p computed at the last breach; may be <= 0 (nothing worth protecting
  /// then). This is the step-down memory inside kTrustBreachWindow turns.
  int breachLevel = 0;

  /// Turns since the last breach; saturates at 999. Default 999 reads
  /// "long ago", so a pre-upgrade member's first breach gets full protection.
  int turnsSinceBreach = kTrustBreachClockMax;

  /// Sum of non-breach negative deltas during the episode (<= 0). Renewed
  /// letdowns totalling -kTrustCapHostility release the cap early.
  int hostility = 0;

  /// A breach is exactly the repair latch arming from a not-armed state
  /// (a judge delta <= -20, a broken promise, or a manual Journal mark).
  /// Re-arming while already armed is NOT a new breach — the caller decides
  /// which case this is and calls this only for the arming one.
  void onBreach({required int longTermTrustScore}) {
    if (capLevel >= 1) {
      // Second breach during an episode: protection ends outright.
      capLevel = 0;
      hostility = 0;
    } else {
      var p = longTermTrustLevelFor(longTermTrustScore);
      if (turnsSinceBreach < kTrustBreachWindow) {
        // Inside the window: protect one level less than the previous
        // breach protected, so a pattern of betrayals runs out of protection.
        p = math.min(p, breachLevel - 1);
      }
      breachLevel = p;
      if (p >= 1) {
        capLevel = p;
        hostility = 0;
      }
    }
    turnsSinceBreach = 0;
  }

  /// Any other applied negative trust delta while an episode is active feeds
  /// hostility; at -kTrustCapHostility the episode ends.
  void noteNegativeDelta(int delta) {
    if (capLevel < 1 || delta >= 0) return;
    hostility += delta;
    if (hostility <= -kTrustCapHostility) endEpisode();
  }

  /// After any applied delta, and at every accrual check: once short-term is
  /// back at tier >= -1 there is nothing left to protect.
  void noteReleaseCheck(int trustLevel) {
    if (capLevel >= 1 && trustTierFor(trustLevel) >= -1) endEpisode();
  }

  void endEpisode() {
    capLevel = 0;
    hostility = 0;
  }

  /// Per-turn hook (applyMoodDecay, before the latch check): the breach
  /// clock advances every turn, including while a repair window is armed.
  void tickBreachClock() {
    turnsSinceBreach = math.min(turnsSinceBreach + 1, kTrustBreachClockMax);
  }

  /// The accrual floor: a negative step during an active episode may not go
  /// below floorOf(capLevel - 1). Positive steps and open-ended accrual are
  /// untouched.
  int floorForNegativeStep(int candidate, int step) {
    if (step >= 0 || capLevel < 1) return candidate;
    return math.max(candidate, floorOf(capLevel - 1));
  }
}
