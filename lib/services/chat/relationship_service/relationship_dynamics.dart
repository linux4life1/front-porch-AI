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

import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/chat/relationship_milestones.dart';

import '../relationship_service.dart';
import '../relationship_tiers.dart';
import 'relationship_scalars.dart';
import 'trust_breach_cap.dart';
import 'trust_ladder.dart';

class RelationshipDynamics {
  RelationshipDynamics(this._h, this._s);

  final RelationshipService _h;
  final RelationshipScalars _s;

  /// Cap state machine scratch: synced from the scalars before every trust
  /// mutation and written back after, so a group speaker swap (which moves
  /// the scalars) can never leave a stale episode behind.
  late final TrustBreachCap _cap = TrustBreachCap();

  TrustBreachCap _syncCap() {
    _cap.capLevel = _s.trustCapLevel;
    _cap.breachLevel = _s.trustBreachLevel;
    _cap.turnsSinceBreach = _s.turnsSinceTrustBreach;
    _cap.hostility = _s.trustCapHostility;
    return _cap;
  }

  void _storeCap(TrustBreachCap cap) {
    _s.trustCapLevel = cap.capLevel;
    _s.trustBreachLevel = cap.breachLevel;
    _s.turnsSinceTrustBreach = cap.turnsSinceBreach;
    _s.trustCapHostility = cap.hostility;
  }

  void applyScoreDelta(int delta, {bool recordMilestone = true}) {
    _s.shortTermDeltasSummary += delta;
    _s.turnsSinceLongTermCheck++;

    if (_s.turnsSinceLongTermCheck >= kLongTermCheckEvery) {
      _evalLongTermGrowth(recordMilestone: recordMilestone);
    }

    if (delta == 0) return;
    final oldScore = _s.affectionScore;
    final oldTier = _s.relationshipTier;
    final oldLabel = RelationshipTiers.bondTierLabel(oldTier);

    _s.affectionScore = (_s.affectionScore + delta).clamp(-300, 300);
    _s.relationshipTier = RelationshipTiers.bondTierFor(_s.affectionScore);

    if (_s.affectionScore != oldScore || _s.relationshipTier != oldTier) {
      debugPrint(
        '[Realism] Short-Term Bond: $oldScore \u2192 ${_s.affectionScore}, '
        'Tier: $oldTier \u2192 ${_s.relationshipTier} (${_h.shortTermTierName})',
      );
      _h.onNotify();
    }
    if (recordMilestone && oldTier != _s.relationshipTier && _h.onTierCrossing != null) {
      _h.onTierCrossing!(TierCrossing(axis: 'bond', oldTier: oldTier, newTier: _s.relationshipTier, oldLabel: oldLabel, newLabel: _h.shortTermTierName));
    }
  }

  void applyTrustDelta(int delta, {bool recordMilestone = true}) {
    if (delta == 0) return;
    final oldTier = _h.trustTier;
    final oldLabel = RelationshipTiers.trustTierLabel(oldTier);
    // A requested drop can arm repair even when the score has reached its floor.
    final wasArmed = _s.pendingTrustRepair;
    final oldValue = _h.activeTrustLevel;
    final newValue = _h.trustLevelForMode(oldValue + delta);
    // Classic uses its own range. Leave any expanded score intact until a
    // delta actually changes the Classic score.
    if (newValue != oldValue) _s.trustLevel = newValue;
    final newTier = _h.trustTier;
    if (_h.trustSplitEnabled && newValue != oldValue) {
      // Trust actually moved: the two-speed drift window re-opens (spec 4.5).
      _s.turnsSinceTrustChange = 0;
    }
    debugPrint(
      '[Realism:Relationship] Trust shifted by $delta -> ${_s.trustLevel}',
    );

    final breached = delta <= -20 && !wasArmed;
    if (breached) {
      _s.pendingTrustRepair = true;
      debugPrint('[Realism:Trust] Severe drop — repair window armed');
    }
    if (_h.trustSplitEnabled) {
      final cap = _syncCap();
      if (breached) {
        cap.onBreach(longTermTrustScore: _s.longTermTrust);
      } else if (delta < 0) {
        cap.noteNegativeDelta(delta);
      }
      cap.noteReleaseCheck(_s.trustLevel);
      _storeCap(cap);
    }
    _h.onNotify();

    if (recordMilestone && oldTier != newTier && _h.onTierCrossing != null) {
      _h.onTierCrossing!(
        TierCrossing(axis: 'trust', oldTier: oldTier, newTier: newTier, oldLabel: oldLabel, newLabel: RelationshipTiers.trustTierLabel(newTier)),
      );
    }
  }

  /// Long-term accrual (spec 4.3). Its own counter, advanced ONLY by the
  /// judge path — parseAndApplyRelationshipDeltas calls it after the bond
  /// delta and before this turn's trust delta (check-before-delta, like
  /// bond). Regen/swipe reverts, promise deltas, repair turns, drift and
  /// every restore never tick it. Keys off the short-term TIER at check
  /// time, never a delta; the breach cap floors negative steps.
  void noteJudgedTrustTurn({bool recordMilestone = true}) {
    if (!_h.trustSplitEnabled) return;
    if (_s.suppressNextTrustTick) {
      // No-baseline regen of a legacy reply (no trust_pre_judge): the
      // original turn's tick is not undone, so the replay skips one.
      _s.suppressNextTrustTick = false;
      debugPrint(
        '[Realism:Trust] Legacy no-baseline replay: accrual tick suppressed once',
      );
      return;
    }
    _s.turnsSinceTrustCheck++;
    if (_s.turnsSinceTrustCheck < kTrustCheckEvery) return;
    _s.turnsSinceTrustCheck = 0;

    final cap = _syncCap();
    cap.noteReleaseCheck(_s.trustLevel);

    if (_s.pendingTrustRepair) {
      // A breach awaiting its apology is not also eroded.
      _storeCap(cap);
      return;
    }

    final t = trustTierFor(_s.trustLevel);
    final rate = longTermTrustAccrualRate(t);
    if (rate == 0) {
      _storeCap(cap);
      return;
    }
    final magnitude = (rate * kLongTermTrustScale).round();
    final step = t < 0 ? -magnitude : magnitude;
    final oldScore = _s.longTermTrust;
    var next = (oldScore + step).clamp(-kLongTermTrustMax, kLongTermTrustMax);
    if (step < 0) next = cap.floorForNegativeStep(next, step);
    _s.longTermTrust = next;
    _storeCap(cap);

    final oldLevel = longTermTrustLevelFor(oldScore);
    final newLevel = longTermTrustLevelFor(next);
    if (next != oldScore) {
      debugPrint(
        '[Realism:Trust] Long-term trust $oldScore -> $next (short-term tier $t, level $newLevel)',
      );
      _h.onNotify();
    }
    if (recordMilestone && oldLevel != newLevel && _h.onTierCrossing != null) {
      _h.onTierCrossing!(
        TierCrossing(
          axis: 'long_term_trust',
          oldTier: oldLevel,
          newTier: newLevel,
          oldLabel: longTermTrustLevelLabel(oldLevel),
          newLabel: longTermTrustLevelLabel(newLevel),
        ),
      );
    }
  }

  /// Two-speed short-term drift (spec 4.5), called from applyMoodDecay right
  /// after applyShortTermDecay — never inside it, which early-returns until
  /// its own 10-turn counter fires. The breach clock advances every turn,
  /// before the latch check; drift itself is frozen while a repair window is
  /// armed (counters do not advance). Drift bypasses applyTrustDelta: no
  /// latch arm, no milestone, no chip, no change-counter reset. In groups it
  /// reads AND writes the speaker's stored slot via decaySpeakerId, never
  /// the live scalars (the per-speaker load would overwrite them), and the
  /// pause reads that member's STORED latch.
  void applyShortTermTrustDrift() {
    if (!_h.trustSplitEnabled) return;
    final isGroup = _h.getIsGroupActive() && !_h.getObserverMode();
    final perSpeaker = isGroup && _h.perSpeakerDecay;
    final speakerId = isGroup ? _h.decaySpeakerId : '';

    if (perSpeaker) {
      // Breach clock first, through the dedicated 999-default read: a
      // pre-upgrade slot has no key and must read "long ago".
      final breach = _h.getGroupTurnsSinceTrustBreach(speakerId);
      _h.setGroupCounter!(
        speakerId,
        'turnsSinceTrustBreach',
        math.min(breach + 1, kTrustBreachClockMax),
      );

      // Frozen while this member's stored latch is armed. Never _s: on
      // try-again the scalars can hold another member's state.
      if (_h.getGroupTrustRepairPending?.call(speakerId) ?? false) return;

      var change = _h.getGroupCounter!(
        speakerId,
        'turnsSinceTrustChange',
        defaultValue: 0,
      );
      change = math.min(change + 1, kTrustChangeCounterMax);
      final drift =
          _h.getGroupCounter!(
            speakerId,
            'turnsSinceTrustDecayCheck',
            defaultValue: 0,
          ) +
          1;
      final every = change <= kTrustActiveWindow
          ? kTrustDriftActiveEvery
          : kTrustDriftIdleEvery;
      _h.setGroupCounter!(speakerId, 'turnsSinceTrustChange', change);
      if (drift < every) {
        _h.setGroupCounter!(speakerId, 'turnsSinceTrustDecayCheck', drift);
        return;
      }
      _h.setGroupCounter!(speakerId, 'turnsSinceTrustDecayCheck', 0);
      final current = _h.getGroupTrustLevel(speakerId);
      final next = current > 0
          ? current - 1
          : current < 0
          ? current + 1
          : current;
      if (next != current) {
        _h.setGroupTrustLevel(speakerId, next);
        debugPrint(
          '[Realism:Trust] Group short-term drift for $speakerId: $current -> $next',
        );
        _h.onNotify();
      }
      return;
    }

    // 1:1 — the scalars are the stored state.
    _s.turnsSinceTrustBreach = math.min(
      _s.turnsSinceTrustBreach + 1,
      kTrustBreachClockMax,
    );
    if (_s.pendingTrustRepair) return; // frozen: counters do not advance
    _s.turnsSinceTrustChange = math.min(
      _s.turnsSinceTrustChange + 1,
      kTrustChangeCounterMax,
    );
    _s.turnsSinceTrustDecayCheck++;
    final every = _s.turnsSinceTrustChange <= kTrustActiveWindow
        ? kTrustDriftActiveEvery
        : kTrustDriftIdleEvery;
    if (_s.turnsSinceTrustDecayCheck < every) return;
    _s.turnsSinceTrustDecayCheck = 0;
    final current = _s.trustLevel;
    final next = current > 0
        ? current - 1
        : current < 0
        ? current + 1
        : current;
    if (next != current) {
      _s.trustLevel = next;
      debugPrint(
        '[Realism:Trust] Short-term drift toward neutral: $current -> $next',
      );
      _h.onNotify();
    }
  }

  void _evalLongTermGrowth({bool recordMilestone = true}) {
    final oldLTScore = _s.longTermScore;
    final oldLTTier = _s.longTermTier;
    final oldLabel = RelationshipTiers.longTermTierLabel(oldLTTier);

    final avgTier = _s.relationshipTier;

    if (avgTier >= 7) {
      _s.longTermScore = (_s.longTermScore + 3).clamp(-300, 300);
    } else if (avgTier >= 4) {
      _s.longTermScore = (_s.longTermScore + 2).clamp(-300, 300);
    } else if (avgTier >= 2) {
      _s.longTermScore = (_s.longTermScore + 1).clamp(-300, 300);
    } else if (avgTier <= -7) {
      _s.longTermScore = (_s.longTermScore - 3).clamp(-300, 300);
    } else if (avgTier <= -4) {
      _s.longTermScore = (_s.longTermScore - 2).clamp(-300, 300);
    } else if (avgTier <= -2) {
      _s.longTermScore = (_s.longTermScore - 1).clamp(-300, 300);
    }

    _s.longTermTier = RelationshipTiers.bondTierFor(_s.longTermScore);
    _s.turnsSinceLongTermCheck = 0;
    _s.shortTermDeltasSummary = 0;

    if (_s.longTermScore != oldLTScore || _s.longTermTier != oldLTTier) {
      debugPrint(
        '[Realism] Long-Term Bond updated: $oldLTScore \u2192 ${_s.longTermScore}, '
        'Tier: $oldLTTier \u2192 ${_s.longTermTier} (${_h.longTermTierName})',
      );
      _h.onNotify();
    } else {
      debugPrint('[Realism] Long-Term Bond check (No change) - Status: ${_s.longTermScore} (${_h.longTermTierName})');
    }
    if (recordMilestone && oldLTTier != _s.longTermTier && _h.onTierCrossing != null) {
      _h.onTierCrossing!(TierCrossing(axis: 'long_term', oldTier: oldLTTier, newTier: _s.longTermTier, oldLabel: oldLabel, newLabel: _h.longTermTierName));
    }
  }

  void applyShortTermDecay() {
    final isGroup = _h.getIsGroupActive() && !_h.getObserverMode();
    final perSpeaker = _h.perSpeakerDecay;
    final speakerId = isGroup ? _h.decaySpeakerId : '';
    var turns = perSpeaker ? _h.getGroupCounter!(speakerId, 'turnsSinceDecayCheck', defaultValue: 0) : _s.turnsSinceDecayCheck;
    turns++;
    if (turns < 10) {
      if (perSpeaker) {
        _h.setGroupCounter!(speakerId, 'turnsSinceDecayCheck', turns);
      } else {
        _s.turnsSinceDecayCheck = turns;
      }
      return;
    }
    if (perSpeaker) {
      _h.setGroupCounter!(speakerId, 'turnsSinceDecayCheck', 0);
    } else {
      _s.turnsSinceDecayCheck = 0;
    }
    {
      if (isGroup) {
        final id = speakerId;
        final current = _h.getGroupAffectionScore(id, defaultValue: _s.affectionScore);
        final next = current > 0
            ? (current - 1).clamp(-300, 300)
            : current < 0
            ? (current + 1).clamp(-300, 300)
            : current;
        _h.setGroupAffectionScore(id, next);
        if (next != 0) {
          debugPrint('[Realism] Group short-term decay for $id: $next');
        }

        if (_h.getShouldTrackInterCharacterRelationships() && _h.getCurrentGroupMemberIds().contains(id)) {
          final rels = Map<String, int>.from(_h.getInterCharacterRelationships(id));
          final fullIds = _h.getCurrentGroupMemberIds();
          if (rels.isNotEmpty) {
            bool relChanged = false;
            rels.forEach((otherId, value) {
              if (!fullIds.contains(otherId)) return;
              if (value > 0) {
                rels[otherId] = (value - 1).clamp(-300, 300);
                relChanged = true;
              } else if (value < 0) {
                rels[otherId] = (value + 1).clamp(-300, 300);
                relChanged = true;
              }
            });
            if (relChanged) {
              _h.setGroupInterCharacterRelationships(id, rels);
              debugPrint('[Realism:Group] Decayed inter-character relationships for $id');
            }
          }
        }
      } else {
        if (_s.affectionScore > 0) {
          _s.affectionScore = (_s.affectionScore - 1).clamp(-300, 300);
        } else if (_s.affectionScore < 0) {
          _s.affectionScore = (_s.affectionScore + 1).clamp(-300, 300);
        }
        if (_s.affectionScore != 0) {
          debugPrint('[Realism] Short-term decay applied: ${_s.affectionScore}');
        }
      }
      _h.onNotify();
    }
  }
}
