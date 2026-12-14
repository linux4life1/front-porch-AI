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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart'
    show NsfwService, RelationshipService, RelationshipTiers;
import 'package:front_porch_ai/services/chat/relationship_service/trust_ladder.dart';
import 'package:front_porch_ai/services/services.dart';

typedef BondRead = ({int score, int tier, String tierName, int target, double progress});

class BondReads {
  const BondReads({
    required this.shortTerm,
    required this.longTerm,
    required this.trust,
    required this.longTermTrust,
    required this.lustOn,
    required this.lustLevel,
    required this.lustTier,
    required this.lustTierName,
    required this.heatLevel,
    required this.refractoryChip,
    required this.refractorySoft,
  });

  final BondRead shortTerm;
  final BondRead longTerm;
  final BondRead trust;
  final BondRead? longTermTrust;

  static BondRead shortTermTrustOf(RelationshipService relationship, int score) {
    final tier = relationship.trustTierForLevel(score);
    return (
      score: relationship.trustLevelForMode(score),
      tier: tier,
      tierName: RelationshipService.trustTierLabel(tier),
      target: relationship.trustTargetForLevel(score),
      progress: relationship.trustPercentForLevel(score),
    );
  }

  static BondRead? longTermTrustOf(RelationshipService relationship, int score) {
    if (!relationship.trustSplitEnabled) return null;
    final level = longTermTrustLevelFor(score);
    return (
      score: score,
      tier: level,
      tierName: longTermTrustLevelLabel(level),
      target: floorOf(level.abs() + 1),
      progress: longTermTrustProgress(score),
    );
  }

  final bool lustOn;
  final int lustLevel;
  final int lustTier;
  final String lustTierName;

  final int heatLevel;

  final String refractoryChip;
  final bool refractorySoft;

  factory BondReads.host(ChatService chat) {
    final rel = chat.relationshipService;
    final nsfw = chat.nsfwService;
    return BondReads(
      shortTerm: (
        score: rel.affectionScore,
        tier: rel.relationshipTier,
        tierName: rel.shortTermTierName,
        target: rel.shortTermProgressTarget,
        progress: rel.shortTermProgressPercent,
      ),
      longTerm: (
        score: rel.longTermScore,
        tier: rel.longTermTier,
        tierName: rel.longTermTierName,
        target: rel.longTermProgressTarget,
        progress: rel.longTermProgressPercent,
      ),
      trust: shortTermTrustOf(rel, rel.trustLevel),
      longTermTrust: longTermTrustOf(rel, rel.longTermTrust),
      lustOn: nsfw.nsfwCooldownEnabled,
      lustLevel: nsfw.arousalLevel.clamp(-100, 100),
      lustTier: nsfw.arousalTier,
      lustTierName: nsfw.arousalTierName,
      heatLevel: nsfw.heatLevel,
      refractoryChip: nsfw.refractoryMinutesRemaining > 0 ? nsfw.refractoryWords.chip : '',
      refractorySoft: nsfw.refractory.soft,
    );
  }

  factory BondReads.member(ChatService chat, CharacterCard member) {
    final rel = chat.relationshipService;
    final affection = chat.getAffectionForGroupCharacter(member);
    final longTerm = chat.getLongTermForGroupCharacter(member);
    final trust = chat.getTrustForGroupCharacter(member);
    final arousal = chat.getArousalForGroupCharacter(member).clamp(-100, 100);
    final lustOn = chat.afterglowRunsFor(member);
    final refractory = lustOn ? chat.getRefractoryForGroupCharacter(member) : (chip: '', soft: false, minutes: 0);
    final shortTier = RelationshipService.bondTierFor(affection);
    final longTier = RelationshipService.bondTierFor(longTerm);
    final longTermTrust = chat.relationshipService.longTermTrustForMember(
      chat.characterIdFor(member),
    );
    return BondReads(
      shortTerm: (
        score: affection,
        tier: shortTier,
        tierName: RelationshipService.bondTierLabel(shortTier),
        target: RelationshipTiers.bondScaleTarget(affection.abs()),
        progress: RelationshipService.bondScalePercent(affection),
      ),
      longTerm: (
        score: longTerm,
        tier: longTier,
        tierName: RelationshipService.longTermTierLabel(longTier),
        target: RelationshipTiers.bondScaleTarget(longTerm.abs()),
        progress: RelationshipService.bondScalePercent(longTerm),
      ),
      trust: shortTermTrustOf(rel, trust),
      longTermTrust: longTermTrustOf(rel, longTermTrust),
      lustOn: lustOn,
      lustLevel: arousal,
      lustTier: NsfwService.arousalTierForLevel(arousal),
      lustTierName: chat.nsfwService.arousalTierNameForLevel(arousal),
      heatLevel: lustOn ? chat.entryDoor.reads.getHeatForGroupCharacter(member) : 0,
      refractoryChip: refractory.chip,
      refractorySoft: refractory.soft,
    );
  }
}
