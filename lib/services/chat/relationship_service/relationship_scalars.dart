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

import 'package:flutter/foundation.dart';

import '../group_realism_keys.dart';
import '../relationship_tiers.dart';
import 'trust_ladder.dart';

class RelationshipScalars {
  int affectionScore = 0;
  int relationshipTier = 0;

  int longTermScore = 0;
  int longTermTier = 0;
  int turnsSinceLongTermCheck = 0;
  int shortTermDeltasSummary = 0;
  int turnsSinceDecayCheck = 0; // counter for short-term relationship decay (every 10 turns)

  int trustLevel = 0; // -100 to 100 (short-term trust)
  String activeFixation = '';
  int fixationLifespan = 0; // turns until fixation naturally clears
  String spatialStance = '';

  bool? withUser;

  bool pendingTrustRepair = false;

  // Trust split (v76). Long-term trust is the slow ladder (-1250..1250);
  // the three counters drive accrual and two-speed drift; the four cap
  // fields are the breach-cap state machine (trust_breach_cap.dart).
  int longTermTrust = 0;
  int turnsSinceTrustCheck = 0; // accrual cadence, judged turns only
  int turnsSinceTrustDecayCheck = 0; // drift cadence
  int turnsSinceTrustChange = 0; // saturates at 99; drives two-speed drift
  int trustCapLevel = 0; // active episode: protected level p >= 1, 0 = none
  int trustBreachLevel = 0; // p computed at the last breach (step-down memory)
  int turnsSinceTrustBreach = 999; // saturates at 999; default reads "long ago"
  int trustCapHostility = 0; // non-breach negative deltas during the episode

  // One-shot: a no-baseline regen of a legacy reply (no trust_pre_judge)
  // suppresses the replayed judge's single accrual tick. Never persisted.
  bool suppressNextTrustTick = false;

  void reset() {
    affectionScore = 0;
    relationshipTier = 0;
    longTermScore = 0;
    longTermTier = 0;
    turnsSinceLongTermCheck = 0;
    shortTermDeltasSummary = 0;
    turnsSinceDecayCheck = 0;
    trustLevel = 0;
    activeFixation = '';
    fixationLifespan = 0;
    spatialStance = '';
    withUser = null;
    pendingTrustRepair = false;
    longTermTrust = 0;
    turnsSinceTrustCheck = 0;
    turnsSinceTrustDecayCheck = 0;
    turnsSinceTrustChange = 0;
    trustCapLevel = 0;
    trustBreachLevel = 0;
    turnsSinceTrustBreach = 999;
    trustCapHostility = 0;
    suppressNextTrustTick = false;
  }

  void seedFromCard({required int shortTermBond, required int longTermBond, required int trustLevel}) {
    affectionScore = shortTermBond.clamp(-300, 300);
    longTermScore = longTermBond.clamp(-300, 300);
    this.trustLevel = trustLevel.clamp(-100, 100);
    relationshipTier = RelationshipTiers.bondTierFor(affectionScore);
    longTermTier = RelationshipTiers.bondTierFor(longTermScore);
  }

  void load({
    required int affectionScore,
    required int longTermScore,
    required int trustLevel,
    String activeFixation = '',
    int fixationLifespan = 0,
    String spatialStance = '',
    bool? withUser,
    bool trustRepairPending = false,
    int turnsSinceLongTermCheck = 0,
    int shortTermDeltasSummary = 0,
    int turnsSinceDecayCheck = 0,
    int longTermTrust = 0,
    int turnsSinceTrustCheck = 0,
    int turnsSinceTrustDecayCheck = 0,
    int turnsSinceTrustChange = 0,
    int trustCapLevel = 0,
    int trustBreachLevel = 0,
    int turnsSinceTrustBreach = 999,
    int trustCapHostility = 0,
  }) {
    this.affectionScore = affectionScore;
    this.longTermScore = longTermScore;
    this.trustLevel = trustLevel;
    this.activeFixation = activeFixation;
    this.fixationLifespan = fixationLifespan;
    this.spatialStance = spatialStance;
    this.withUser = withUser;
    pendingTrustRepair = trustRepairPending;
    this.turnsSinceLongTermCheck = turnsSinceLongTermCheck;
    this.shortTermDeltasSummary = shortTermDeltasSummary;
    this.turnsSinceDecayCheck = turnsSinceDecayCheck;
    this.longTermTrust = longTermTrust;
    this.turnsSinceTrustCheck = turnsSinceTrustCheck;
    this.turnsSinceTrustDecayCheck = turnsSinceTrustDecayCheck;
    this.turnsSinceTrustChange = turnsSinceTrustChange;
    this.trustCapLevel = trustCapLevel;
    this.trustBreachLevel = trustBreachLevel;
    this.turnsSinceTrustBreach = turnsSinceTrustBreach;
    this.trustCapHostility = trustCapHostility;

    relationshipTier = RelationshipTiers.bondTierFor(this.affectionScore);
    longTermTier = RelationshipTiers.bondTierFor(this.longTermScore);
  }

  Map<String, Object> captureTrustState() => {
    'trustLevel': trustLevel,
    'pendingTrustRepair': pendingTrustRepair,
    GroupRealismKeys.longTermTrust: longTermTrust,
    GroupRealismKeys.turnsSinceTrustCheck: turnsSinceTrustCheck,
    GroupRealismKeys.turnsSinceTrustDecayCheck: turnsSinceTrustDecayCheck,
    GroupRealismKeys.turnsSinceTrustChange: turnsSinceTrustChange,
    GroupRealismKeys.trustCapLevel: trustCapLevel,
    GroupRealismKeys.trustBreachLevel: trustBreachLevel,
    GroupRealismKeys.turnsSinceTrustBreach: turnsSinceTrustBreach,
    GroupRealismKeys.trustCapHostility: trustCapHostility,
  };

  void restoreTrustState(Map state, {bool keepSplit = false}) {
    final fullStamp = state['trustLevel'] is num;
    trustLevel = (state['trustLevel'] as num?)?.toInt() ?? trustLevel;
    if (state.containsKey('pendingTrustRepair')) {
      final latch = state['pendingTrustRepair'];
      pendingTrustRepair = latch == true || latch == 1;
    }
    if (keepSplit) return;
    int pick(String key, int current) =>
        (state[key] as num?)?.toInt() ??
        (fullStamp ? GroupRealismKeys.freshTrust[key]! : current);

    longTermTrust =
        ((state[GroupRealismKeys.longTermTrust] as num?)?.toInt() ??
                (fullStamp ? seedLongTermTrust(trustLevel) : longTermTrust))
            .clamp(-kLongTermTrustMax, kLongTermTrustMax);
    turnsSinceTrustCheck = pick(
      GroupRealismKeys.turnsSinceTrustCheck,
      turnsSinceTrustCheck,
    );
    turnsSinceTrustDecayCheck = pick(
      GroupRealismKeys.turnsSinceTrustDecayCheck,
      turnsSinceTrustDecayCheck,
    );
    turnsSinceTrustChange = pick(
      GroupRealismKeys.turnsSinceTrustChange,
      turnsSinceTrustChange,
    );
    trustCapLevel = pick(GroupRealismKeys.trustCapLevel, trustCapLevel);
    trustBreachLevel = pick(
      GroupRealismKeys.trustBreachLevel,
      trustBreachLevel,
    );
    turnsSinceTrustBreach = pick(
      GroupRealismKeys.turnsSinceTrustBreach,
      turnsSinceTrustBreach,
    );
    trustCapHostility = pick(
      GroupRealismKeys.trustCapHostility,
      trustCapHostility,
    );
  }

  void decayFixationOneTurn() {
    if (fixationLifespan > 0) {
      fixationLifespan--;
      if (fixationLifespan == 0) {
        activeFixation = '';
      }
    }
  }

  void updateFixationFromEvalResult(String rawTopic, {bool isOneShot = false}) {
    decayFixationOneTurn();

    String f = rawTopic.trim();
    if (f.toLowerCase() == 'none' || f.isEmpty) {
      activeFixation = '';
      fixationLifespan = 0;
      if (isOneShot) {
        debugPrint('[Realism:OneShot] Fixation decayed and cleared.');
      }
    } else if (f != activeFixation) {
      activeFixation = f;
      fixationLifespan = 3;
      if (isOneShot) {
        debugPrint('[Realism:OneShot] New obsession: $f (3 turns)');
      }
    }
  }

  void sanitizeFixationIfTooLong() {
    if (activeFixation.length > 200) {
      activeFixation = activeFixation.substring(0, 200).trimRight() + '…';
      if (fixationLifespan <= 0) fixationLifespan = 3;
    }
  }

  void setSpatialStance(String v) {
    spatialStance = (v.toLowerCase() == 'none' || v.isEmpty) ? '' : v;
  }

  void applyWithUserVerdict(bool? v) {
    if (v != null) withUser = v;
  }

  void setTrustLevelForRevert(int v) {
    trustLevel = v.clamp(-100, 100);
  }
}
