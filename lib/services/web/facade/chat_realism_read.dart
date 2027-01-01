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

import 'package:front_porch_ai/models/models.dart' show CharacterCard;
import 'package:front_porch_ai/services/chat/chat.dart'
    show HeatMeter, NeedsSimulation, RelationshipService, RelationshipTiers, moodDisplayLine, moodIntensityRank, visibleNeedsFor;
import 'package:front_porch_ai/services/avatar_gallery.dart'
    show expressionsFrom;
import 'package:front_porch_ai/services/chat/relationship_service/trust_ladder.dart';
import 'package:front_porch_ai/services/services.dart';

class ChatRealismRead {
  ChatRealismRead(this._chat);

  final ChatService _chat;

  Map<String, dynamic> _innerLife(String? memberId) {
    final mood = _chat.realism.mood;
    if (!mood.allowed) return const {};
    final feelings = mood.visibleFeelings(memberId);
    return {
      'innerLifeSwitch': mood.switchFor(memberId),
      'innerLifeMemberId': ?memberId,
      'innerLifeBusy': _chat.isTurnBusy,
      if (feelings != null) ...{
        // Cached clients still read the original text list.
        'innerLife': [for (final f in feelings) f.line],
        'innerLifeDetails': [
          for (final f in feelings)
            {'name': f.name, 'strength': f.strength, 'level': f.level, 'open': f.open, 'explanation': f.explanation},
        ],
      },
    };
  }

  Map<String, dynamic>? participantRealism(String participantId) {
    for (final p in _chat.cast) {
      if (p.id != participantId) continue;
      if (!p.realismEnabled) return {'realismEnabled': false};
      if (p.isHost) return {'realismEnabled': true, ...snapshot()};
      final card = p.card;
      final memberId = _chat.characterIdFor(card);
      if (!_chat.realismEnabledFor(memberId)) {
        return {'realismEnabled': false, 'realismAllowed': _chat.realismAllowed};
      }
      final rel = _chat.relationshipService;
      final emotion = _chat.getEmotionForGroupCharacter(card) ?? '';
      final intensity = _chat.getEmotionIntensityForGroupCharacter(card) ?? '';
      final memberMood = _chat.getMoodForGroupCharacter(card);
      final bondScore = _chat.getAffectionForGroupCharacter(card);
      final trustLevel = _chat.getTrustForGroupCharacter(card);
      final lustOn = _chat.afterglowRunsFor(card);
      final arousalLevel = lustOn ? _chat.getArousalForGroupCharacter(card) : 0;
      final longTermScore = _chat.getLongTermForGroupCharacter(card);
      return {
        'realismEnabled': true,
        'bond': {
          'score': bondScore,
          'tier': rel.bondTierNameForScore(bondScore),
          'percent': rel.bondPercentForScore(bondScore),
          'details': RelationshipTiers.bondDetails(bondScore),
        },
        'longTerm': {
          'score': longTermScore,
          'tier': rel.longTermTierNameForScore(longTermScore),
          'percent': rel.bondPercentForScore(longTermScore),
          'details': RelationshipTiers.bondDetails(longTermScore, longTerm: true),
        },
        'trust': _shortTermTrustJson(rel, trustLevel),
        'classicTrustEnabled': !rel.trustSplitEnabled,
        if (rel.trustSplitEnabled) 'longTermTrust': _longTermTrustJson(rel.longTermTrustForMember(memberId)),
        if (!card.isLite) ..._innerLife(memberId),
        'emotion': emotion,
        'emotionIntensity': intensity,
        'emotionLevel': moodIntensityRank(intensity),
        'mood': intensity.isNotEmpty ? '$emotion ($intensity)' : emotion,
        'emotionCause': memberMood?.cause ?? '',
        'emotionHeld': memberMood?.held ?? 0,
        'moodLine': memberMood == null ? '' : moodDisplayLine(memberMood),
        'arousal': {'level': arousalLevel, 'tier': _chat.nsfwService.arousalTierNameForLevel(arousalLevel)},
        if (_chat.nsfwService.heatOn) 'heat': _heatJson(lustOn ? _chat.entryDoor.reads.getHeatForGroupCharacter(card) : 0),
        'lustOn': lustOn,
        'refractoryLabel': lustOn ? _chat.getRefractoryForGroupCharacter(card).chip : '',
        'expressionLabel': _chat.expressionsEnabled && expressionsFrom(card.avatarImages).isNotEmpty ? (_chat.expressionLabelFor(card) ?? '') : '',
        'fixation': _chat.getFixationForGroupCharacter(card) ?? '',
        'needsEnabled': _chat.needsActiveFor(memberId),
        'needs': _chat.needsActiveFor(memberId) ? visibleNeedsFor(_chat.getNeedsForGroupCharacter(card), card) : const <String, int>{},
        'needsUrgentAt': NeedsSimulation.needUrgentThreshold,
        'needsCriticalAt': NeedsSimulation.needCriticalThreshold,
        'enjoysLowHygiene': card.frontPorchExtensions?.enjoysLowHygiene ?? false,
      };
    }
    return null;
  }

  Map<String, dynamic> snapshot() {
    final rel = _chat.relationshipService;
    final nsfw = _chat.nsfwService;
    return {
      'realismEnabled': _chat.realismEnabled,
      if (!_chat.realismEnabled) 'realismAllowed': _chat.realismAllowed,
      if (!_chat.realismEnabled) 'realismSwitch': _chat.realismChatSwitch,
      'bond': {
        'score': rel.affectionScore,
        'tier': rel.shortTermTierName,
        'percent': rel.shortTermProgressPercent,
        'details': RelationshipTiers.bondDetails(rel.affectionScore),
      },
      'longTerm': {
        'score': rel.longTermScore,
        'tier': rel.longTermTierName,
        'percent': rel.longTermProgressPercent,
        'details': RelationshipTiers.bondDetails(rel.longTermScore, longTerm: true),
      },
      'trust': _shortTermTrustJson(rel, rel.trustLevel),
      'classicTrustEnabled': !rel.trustSplitEnabled,
      if (rel.trustSplitEnabled) 'longTermTrust': _longTermTrustJson(rel.longTermTrust),
      if (!_chat.isGroupMode) ..._innerLife(null),
      'emotion': _chat.characterEmotion,
      'emotionIntensity': _chat.emotionIntensity,
      'emotionLevel': moodIntensityRank(_chat.emotionIntensity),
      'mood': _chat.moodLabel,
      'emotionCause': _chat.emotionCause,
      'emotionHeld': _chat.emotionHeldTurns,
      'moodLine': _chat.moodLine,
      'arousal': nsfw.nsfwCooldownEnabled ? {'level': nsfw.arousalLevel, 'tier': nsfw.arousalTierName} : {'level': 0, 'tier': nsfw.arousalTierNameForLevel(0)},
      if (nsfw.heatOn) 'heat': _heatJson(nsfw.nsfwCooldownEnabled ? nsfw.heatLevel : 0),
      'lustOn': nsfw.nsfwCooldownEnabled,
      'refractoryLabel': nsfw.nsfwCooldownEnabled && !_chat.isGroupMode ? nsfw.refractoryWords.chip : '',
      'fixation': rel.activeFixation,
      'needsEnabled': _chat.needsActive,
      'needs': _chat.needsActive ? visibleNeedsFor(_chat.needsSimulation.vector, _chat.activeCharacter) : <String, int>{},
      'needsUrgentAt': NeedsSimulation.needUrgentThreshold,
      'needsCriticalAt': NeedsSimulation.needCriticalThreshold,
      'enjoysLowHygiene': _chat.activeCharacter?.frontPorchExtensions?.enjoysLowHygiene ?? false,
    };
  }

  static Map<String, Object> _shortTermTrustJson(RelationshipService rel, int score) {
    final rung = rel.trustSplitEnabled ? RelationshipTiers.trustRungProgress(score) : null;
    return {
      'level': rel.trustLevelForMode(score),
      'tier': rel.trustTierNameForLevel(score),
      'percent': rel.trustPercentForLevel(score),
      'details': RelationshipTiers.trustDetails(score, classic: !rel.trustSplitEnabled),
      if (rung != null) 'rung': {'points': rung.points, 'target': rung.target},
    };
  }

  static Map<String, Object> _longTermTrustJson(int score) {
    final level = longTermTrustLevelFor(score);
    return {
      'score': score,
      'level': level,
      'label': longTermTrustLevelLabel(level),
      'percent': longTermTrustProgress(score),
      'details': RelationshipTiers.longTermTrustDetails(score),
    };
  }

  static Map<String, Object> _heatJson(int level) => {
    'level': level,
    'tier': HeatMeter.tierName(level),
  };

  static Map<String, Object> heatFields(ChatService chat, CharacterCard? owner, {required bool runs}) {
    if (!chat.nsfwService.heatOn) return const {};
    final level = !runs
        ? 0
        : chat.isGroupMode
        ? (owner == null ? 0 : chat.entryDoor.reads.getHeatForGroupCharacter(owner))
        : chat.nsfwService.heatLevel;
    return {'heatLevel': level, 'heatTier': HeatMeter.tierName(level)};
  }
}
