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

import 'package:front_porch_ai/services/chat/relationship_milestones.dart';

import 'relationship_service/relationship_service.dart';
import 'relationship_tiers.dart';

export 'relationship_service/relationship_rewind.dart' show rejectedTurnRewindPatch;

const int kLongTermCheckEvery = 3;

class RelationshipService {
  final VoidCallback onNotify;
  final Future<void> Function() onSaveChat;

  final bool Function() getIsGroupActive;
  final bool Function() getObserverMode;
  final int Function() getGroupCharacterCount;
  final bool Function() getShouldTrackInterCharacterRelationships;
  final String Function() getCurrentSpeakerIdForRealism;
  final Set<String> Function() getCurrentGroupMemberIds;
  final List<String> Function(String selfId) getOtherGroupMemberIds;
  final Map<String, String> Function(String selfId) getOtherGroupMemberIdToLowerName;
  final String Function() getRecentExchangeLowerText;
  final int Function() getMessageCount;
  final bool Function() getIsGroupRealismActive;

  final int Function(String charId, {int defaultValue}) getGroupAffectionScore;
  final void Function(String charId, int value) setGroupAffectionScore;
  final int Function(String charId, {int defaultValue}) getGroupLongTermScore;
  final void Function(String charId, int value) setGroupLongTermScore;
  final int Function(String charId, {int defaultValue}) getGroupTrustLevel;
  final void Function(String charId, int value) setGroupTrustLevel;
  final String Function(String charId, {String defaultValue}) getGroupFixation;
  final void Function(String charId, String value) setGroupFixation;
  final int Function(String charId, {int defaultValue}) getGroupFixationLifespan;
  final void Function(String charId, int value) setGroupFixationLifespan;
  final int Function(String charId, {int defaultValue}) getGroupRelationshipTier;
  final void Function(String charId, int value) setGroupRelationshipTier;
  final int Function(String charId, {int defaultValue}) getGroupLongTermTier;
  final void Function(String charId, int value) setGroupLongTermTier;
  final String Function(String charId, {String defaultValue}) getGroupSpatialStance;
  final void Function(String charId, String value) setGroupSpatialStance;
  final bool? Function(String charId)? getGroupWithUser;
  final void Function(String charId, bool? value)? setGroupWithUser;

  final Map<String, int> Function(String charId) getGroupInterCharacterRelationships;
  final void Function(String charId, Map<String, int> rels) setGroupInterCharacterRelationships;

  final int Function(String charId, String key, {int defaultValue})? getGroupCounter;
  final void Function(String charId, String key, int value)? setGroupCounter;

  final void Function(TierCrossing crossing)? onTierCrossing;

  final RelationshipScalars _s = RelationshipScalars();
  late final RelationshipDynamics _dynamics = RelationshipDynamics(this, _s);
  late final RelationshipGroupSync _groupSync = RelationshipGroupSync(this, _s);
  late final RelationshipRewinder _rewinder = RelationshipRewinder(this, _s);

  bool get pendingTrustRepair => _s.pendingTrustRepair;
  set pendingTrustRepair(bool v) => _s.pendingTrustRepair = v;

  RelationshipService({
    required this.onNotify,
    required this.onSaveChat,
    required this.getIsGroupActive,
    required this.getObserverMode,
    required this.getGroupCharacterCount,
    required this.getShouldTrackInterCharacterRelationships,
    required this.getCurrentSpeakerIdForRealism,
    required this.getCurrentGroupMemberIds,
    required this.getOtherGroupMemberIds,
    required this.getOtherGroupMemberIdToLowerName,
    required this.getRecentExchangeLowerText,
    required this.getMessageCount,
    required this.getIsGroupRealismActive,
    required this.getGroupAffectionScore,
    required this.setGroupAffectionScore,
    required this.getGroupLongTermScore,
    required this.setGroupLongTermScore,
    required this.getGroupTrustLevel,
    required this.setGroupTrustLevel,
    required this.getGroupFixation,
    required this.setGroupFixation,
    required this.getGroupFixationLifespan,
    required this.setGroupFixationLifespan,
    required this.getGroupRelationshipTier,
    required this.setGroupRelationshipTier,
    required this.getGroupLongTermTier,
    required this.setGroupLongTermTier,
    this.getGroupCounter,
    this.setGroupCounter,
    required this.getGroupSpatialStance,
    required this.setGroupSpatialStance,
    this.getGroupWithUser,
    this.setGroupWithUser,
    required this.getGroupInterCharacterRelationships,
    required this.setGroupInterCharacterRelationships,
    this.onTierCrossing,
  });

  int get affectionScore => _s.affectionScore;
  int get relationshipTier => _s.relationshipTier;
  int get longTermScore => _s.longTermScore;
  int get longTermTier => _s.longTermTier;
  int get trustLevel => _s.trustLevel;
  int get trustTier => RelationshipTiers.bondTierFor(_s.trustLevel);

  String get activeFixation => _s.activeFixation;
  int get fixationLifespan => _s.fixationLifespan;
  String get spatialStance => _s.spatialStance;
  bool? get withUser => _s.withUser;

  int get turnsSinceLongTermCheck => _s.turnsSinceLongTermCheck;
  int get shortTermDeltasSummary => _s.shortTermDeltasSummary;

  int get shortTermProgressTarget => RelationshipTiers.bondScaleTarget(_s.affectionScore.abs());
  int get shortTermProgressBase => RelationshipTiers.bondScaleBase(_s.affectionScore.abs());
  double get shortTermProgressPercent => bondScalePercent(_s.affectionScore);

  int get longTermProgressTarget => RelationshipTiers.bondScaleTarget(_s.longTermScore.abs());
  double get longTermProgressPercent => bondScalePercent(_s.longTermScore);

  int get trustProgressTarget => RelationshipTiers.trustScaleTarget(_s.trustLevel.abs());
  double get trustProgressPercent => trustScalePercent(_s.trustLevel);

  String get shortTermTierName => bondTierLabel(_s.relationshipTier);

  String get longTermTierName => longTermTierLabel(_s.longTermTier);

  String get trustTierName => trustTierLabel(trustTier);

  static double bondScalePercent(int score) => RelationshipTiers.bondScalePercent(score);

  static double trustScalePercent(int level) => RelationshipTiers.trustScalePercent(level);

  static String bondTierLabel(int tier) => RelationshipTiers.bondTierLabel(tier);

  static String longTermTierLabel(int tier) => RelationshipTiers.longTermTierLabel(tier);

  static String trustTierLabel(int tier) => RelationshipTiers.trustTierLabel(tier);

  static int bondTierFor(int score) => RelationshipTiers.bondTierFor(score);

  int calculateTier(int score) => RelationshipTiers.bondTierFor(score);

  String bondTierNameForScore(int score) => bondTierLabel(calculateTier(score));
  String longTermTierNameForScore(int score) => longTermTierLabel(calculateTier(score));
  String trustTierNameForLevel(int level) => trustTierLabel(calculateTier(level));
  double bondPercentForScore(int score) => bondScalePercent(score);
  double trustPercentForLevel(int level) => trustScalePercent(level);

  bool get perSpeakerDecay =>
      getIsGroupActive() && !getObserverMode() && getGroupCounter != null && setGroupCounter != null;

  String get decaySpeakerId => getCurrentSpeakerIdForRealism();

  Map<String, int> getInterCharacterRelationships(String charId) {
    if (!getIsGroupRealismActive()) return const {};
    final raw = getGroupInterCharacterRelationships(charId);
    if (raw.isNotEmpty) {
      return raw.map((k, v) => MapEntry(k.toString(), (v as num).toInt()));
    }
    return const {};
  }

  void loadScalars({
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
  }) => _s.load(
    affectionScore: affectionScore,
    longTermScore: longTermScore,
    trustLevel: trustLevel,
    activeFixation: activeFixation,
    fixationLifespan: fixationLifespan,
    spatialStance: spatialStance,
    withUser: withUser,
    trustRepairPending: trustRepairPending,
    turnsSinceLongTermCheck: turnsSinceLongTermCheck,
    shortTermDeltasSummary: shortTermDeltasSummary,
    turnsSinceDecayCheck: turnsSinceDecayCheck,
  );

  void resetForFreshChat() => _s.reset();

  void seedFromCardV2OrExt({required int shortTermBond, required int longTermBond, required int trustLevel}) =>
      _s.seedFromCard(shortTermBond: shortTermBond, longTermBond: longTermBond, trustLevel: trustLevel);

  void loadRelationshipScalarsForSpeaker(String charId) => _groupSync.loadRelationshipScalarsForSpeaker(charId);

  void saveRelationshipScalarsToGroup(String charId) => _groupSync.saveRelationshipScalarsToGroup(charId);

  void applyScoreDelta(int delta, {bool recordMilestone = true}) =>
      _dynamics.applyScoreDelta(delta, recordMilestone: recordMilestone);

  void applyTrustDelta(int delta, {bool recordMilestone = true}) =>
      _dynamics.applyTrustDelta(delta, recordMilestone: recordMilestone);

  void applyShortTermDecay() => _dynamics.applyShortTermDecay();

  void decayFixationOneTurn() => _s.decayFixationOneTurn();

  void updateFixationFromEvalResult(String rawTopic, {bool isOneShot = false}) =>
      _s.updateFixationFromEvalResult(rawTopic, isOneShot: isOneShot);

  void sanitizeFixationIfTooLong() => _s.sanitizeFixationIfTooLong();

  void setSpatialStance(String v) => _s.setSpatialStance(v);

  void applyWithUserVerdict(bool? v) => _s.applyWithUserVerdict(v);

  void setWithUser(bool? v) => _s.withUser = v;

  void consumePendingTrustRepair() => _s.pendingTrustRepair = false;

  void setTrustLevelForRevert(int v) => _s.setTrustLevelForRevert(v);

  Map<String, dynamic> captureCadenceAndFeelings() => _rewinder.captureCadenceAndFeelings();

  void updateInterCharacterRelationship(String fromCharId, String toCharId, int delta) =>
      _rewinder.updateInterCharacterRelationship(fromCharId, toCharId, delta);

  void ensureInterCharacterRelationshipsSeeded(String charId) =>
      _rewinder.ensureInterCharacterRelationshipsSeeded(charId);

  void updateInterCharacterFeelingsFromRecentExchange(String speakerId) =>
      _rewinder.updateInterCharacterFeelingsFromRecentExchange(speakerId);

  void applyInterCharacterDeltas(String speakerId, Map<String, int> deltas) =>
      _rewinder.applyInterCharacterDeltas(speakerId, deltas);

  void restoreFromMessageState(Map<dynamic, dynamic> state, {String? groupSpeakerId}) =>
      _rewinder.restoreFromMessageState(state, groupSpeakerId: groupSpeakerId);
}
