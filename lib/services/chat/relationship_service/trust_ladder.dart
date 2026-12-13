// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Pure trust-split math (spec 2026-12-12-trust-split-design.md, section A):
// the long-term ladder floors, accrual rates and cadences, the short-term
// tier bounds, drift windows, swing thresholds and the breach-cap constants.
// No Flutter, no service state — everything here is a pure function of ints.

/// Cumulative floors for long-term trust levels 1..7 (gaps never shrink:
/// 100, 150, 150, 175, 200, 225, 250). The score clamps to +/-1250.
const List<int> kLongTermTrustFloors = [100, 250, 400, 575, 775, 1000, 1250];

/// Accrual per check by |short-term tier|: tiers 2-3 -> 7, tier 4 -> 14,
/// tiers >= 5 -> 21. One scale constant scales both signs.
const List<int> kLongTermTrustRates = [7, 14, 21];
const double kLongTermTrustScale = 1.0;
const int kLongTermTrustMax = 1250; // top floor; the score clamps here

/// The long-term accrual counter advances only on judged trust turns,
/// and fires every kTrustCheckEvery of them.
const int kTrustCheckEvery = 3;

/// Two-speed short-term drift: while a trust change happened within the last
/// kTrustActiveWindow turns, drift moves 1 point every kTrustDriftActiveEvery
/// turns (bond's own pace); once quiet longer, every kTrustDriftIdleEvery.
const int kTrustDriftIdleEvery = 3;
const int kTrustDriftActiveEvery = 10;
const int kTrustActiveWindow = 10;

/// |trust| at which short-term tiers 1..7 begin. Tiers 0-5 keep today's
/// bond boundaries exactly, so no chat with |trust| <= 89 changes tier name.
const List<int> kTrustTierBounds = [5, 15, 30, 50, 80, 90, 97];

/// A derived swing: measured movement >= kTrustSwingMeasured in one turn;
/// fresh at age 0..kTrustSwingFreshMax, fading through kTrustSwingWindow-1,
/// gone at kTrustSwingWindow. Age counts USER turns after the stamp.
const int kTrustSwingMeasured = 14;
const int kTrustSwingFreshMax = 2;
const int kTrustSwingWindow = 6;

/// Breach cap: a breach inside kTrustBreachWindow turns of the previous one
/// protects one level less; renewed non-breach letdowns totalling
/// -kTrustCapHostility release the episode early.
const int kTrustBreachWindow = 600;
const int kTrustCapHostility = 15;

/// Saturating ceilings for the two counters that must not overflow a long
/// chat: the breach clock (default 999 = "long ago") and the change counter.
const int kTrustBreachClockMax = 999;
const int kTrustChangeCounterMax = 99;

/// Short-term trust tier of a -100..+100 level. Equals `bondTierFor` for
/// |v| <= 89 at tiers 0..±5; tiers ±6/±7 become reachable (bounds 90 and 97).
int trustTierFor(int s) {
  final a = s.abs();
  var t = 0;
  for (final b in kTrustTierBounds) {
    if (a >= b) t++;
  }
  return s < 0 ? -t : t;
}

/// Signed long-term level: count of floors <= |score|, signed with the score.
/// 0 = "Neutral"; +7/-7 are the ends of the ladder.
int longTermTrustLevelFor(int score) {
  final a = score.abs();
  var level = 0;
  for (final f in kLongTermTrustFloors) {
    if (a >= f) level++;
  }
  return score < 0 ? -level : level;
}

/// The score a level protects: floorOf(0) = 0, floorOf(k) = floors[k-1].
int floorOf(int level) {
  if (level <= 0) return 0;
  if (level > kLongTermTrustFloors.length) return kLongTermTrustFloors.last;
  return kLongTermTrustFloors[level - 1];
}

/// The one seed rule: clamp ±99. Applied only in the v76 migration, on full
/// stamps without a long-term key, on .fpchat heads without one, and on group
/// slots without one. Never on ordinary load, never from a partial map.
int seedLongTermTrust(int trust) => trust.clamp(-99, 99);

/// Progress within the current level (0..1). Level 0 runs 0 -> 100; the top
/// level is full at the last floor.
double longTermTrustProgress(int score) {
  final a = score.abs();
  final level = longTermTrustLevelFor(score).abs();
  if (level >= kLongTermTrustFloors.length) return 1.0;
  final base = floorOf(level);
  final next = kLongTermTrustFloors[level];
  final total = next - base;
  return total <= 0 ? 1.0 : ((a - base) / total).clamp(0.0, 1.0);
}

/// Accrual magnitude for a short-term tier at check time (never the delta):
/// |t| >= 5 -> 21, |t| >= 4 -> 14, |t| >= 2 -> 7, tiers -1..1 -> 0.
int longTermTrustAccrualRate(int tier) {
  final a = tier.abs();
  if (a >= 5) return kLongTermTrustRates[2];
  if (a >= 4) return kLongTermTrustRates[1];
  if (a >= 2) return kLongTermTrustRates[0];
  return 0;
}

/// Long-term trust has its own label set (level 0 is "Neutral", which the
/// single-bar era never had). Wording is cosmetic; levels are load-bearing.
String longTermTrustLevelLabel(int level) {
  switch (level) {
    case 7:
      return 'Blind Trust';
    case 6:
      return 'Unshakeable';
    case 5:
      return 'Deeply Trusted';
    case 4:
      return 'Confidant';
    case 3:
      return 'Trusted';
    case 2:
      return 'Reliable';
    case 1:
      return 'Familiar';
    case 0:
      return 'Neutral';
    case -1:
      return 'Doubted';
    case -2:
      return 'Questioned';
    case -3:
      return 'Unreliable';
    case -4:
      return 'Let Down';
    case -5:
      return 'Betrayed';
    case -6:
      return 'Deeply Betrayed';
    case -7:
      return 'Irredeemable';
    default:
      return 'Unknown';
  }
}

/// Bar segment for |s| on the short-term trust bar: base = greatest tier
/// bound <= |s| (0 if none), target = least bound > |s| (100 if none). The
/// fill and the tier name agree because both come from kTrustTierBounds.
int trustTierSegmentBase(int abs) {
  var base = 0;
  for (final b in kTrustTierBounds) {
    if (abs >= b) base = b;
  }
  return base;
}

int trustTierSegmentTarget(int abs) {
  for (final b in kTrustTierBounds) {
    if (abs < b) return b;
  }
  return 100;
}
