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
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/trust_swing.dart';
import 'package:front_porch_ai/services/chat/relationship_service/trust_ladder.dart';

class RelationshipInjection {
  final RelationshipService relationshipService;

  final bool Function() getRealismEnabled;
  final bool Function() getIsGroupNonObserverMode;
  final String Function() getCurrentSpeakerIdForRealism;
  final List<CharacterCard> Function() getGroupCharacters;
  final CharacterCard? Function() getActiveCharacter;
  final bool Function() getShouldTrackInterCharacterRelationships;
  final int Function(String charId, String key, {int defaultValue}) getGroupInt;
  final String Function(CharacterCard) getCharacterIdFromCard;
  final Map<String, int> Function(String speakerId)
  getInterCharacterRelationships;
  final List<ChatMessage> Function()? getMessages;
  final Map<String, dynamic>? Function()? getPendingMetadata;

  RelationshipInjection({
    required this.relationshipService,
    required this.getRealismEnabled,
    required this.getIsGroupNonObserverMode,
    required this.getCurrentSpeakerIdForRealism,
    required this.getGroupCharacters,
    required this.getActiveCharacter,
    required this.getShouldTrackInterCharacterRelationships,
    required this.getGroupInt,
    required this.getCharacterIdFromCard,
    required this.getInterCharacterRelationships,
    this.getMessages,
    this.getPendingMetadata,
  });

  static const String voiceNote =
      'Express this through the character\'s own personality and voice — '
      'warmth from a harsh, guarded, or dominant character surfaces in THEIR '
      'fashion (grudging, teasing, subtle acts of care), never as generic '
      'sweetness that erases who they are.';

  ({
    String name,
    int longTier,
    int shortTier,
    int trust,
    int longTrustLevel,
    String? id,
  })
  _speaker() {
    if (getIsGroupNonObserverMode()) {
      final id = getCurrentSpeakerIdForRealism();
      final chars = getGroupCharacters();
      final card = chars.where((c) => getCharacterIdFromCard(c) == id).firstOrNull;
      return (
        name: card?.name ?? 'the character',
        longTier: getGroupInt(id, 'longTermTier'),
        shortTier: getGroupInt(id, 'relationshipTier'),
        trust: getGroupInt(id, GroupRealismKeys.trust),
        longTrustLevel: longTermTrustLevelFor(
          relationshipService.longTermTrustForMember(id),
        ),
        id: id,
      );
    }
    return (
      name: getActiveCharacter()?.name ?? 'the character',
      longTier: relationshipService.longTermTier,
      shortTier: relationshipService.relationshipTier,
      trust: relationshipService.trustLevel,
      longTrustLevel: relationshipService.longTermTrustLevel,
      id: null,
    );
  }

  TrustSwing? _trustSwing(String? id, int trust) {
    final cast = id == null ? const <CharacterCard>[] : getGroupCharacters();
    return deriveTrustSwing(
      messages: (getMessages?.call() ?? const <ChatMessage>[]).reversed,
      liveTrust: trust,
      pending: getPendingMetadata?.call(),
      isSpeaker: (message) {
        if (id == null) return true;
        final speaker = resolveGroupSpeakerForMessage(
          cast,
          message,
          logOnMiss: false,
        );
        return speaker != null && getCharacterIdFromCard(speaker) == id;
      },
    );
  }

  String _bondSentence(
    String name,
    int longTier, {
    required bool legacyNeutralTrust,
  }) {
    String bond;
    var bondIsNeutral = false;
    if (longTier >= 7) {
      bond =
          '$name views {{user}} as a soulmate or life partner — the long-term '
          'commitment is unbreakable.';
    } else if (longTier >= 4) {
      bond =
          '$name feels a deepening, stable connection and sees a real future '
          'with {{user}}.';
    } else if (longTier <= -4) {
      bond =
          '$name holds deep-seated resentment toward {{user}} — even when the '
          'moment feels lighter, the underlying hostility remains.';
    } else if (longTier <= -1) {
      bond =
          '$name carries some lingering wariness toward {{user}} from past '
          'hurts — nothing hardened yet, but the closeness that was lost has '
          'not fully grown back.';
    } else {
      bondIsNeutral = true;
      bond =
          '$name\'s long-term bond with {{user}} is developing normally — '
          'neither racing ahead nor breaking down.';
    }
    if (legacyNeutralTrust && bondIsNeutral) {
      bond +=
          ' Trust is not the live question between them right now — $name '
          'engages on the merits of the moment, assuming neither the best nor '
          'the worst.';
    }
    return bond;
  }

  String _tensionSentence(String name, int shortTier) {
    return switch (shortTier) {
      >= 10 =>
        'Right now $name is completely open, vulnerable, and emotionally '
            'intertwined with {{user}}.',
      >= 8 =>
        'Right now $name is deeply attached, prioritizing {{user}} above '
            'everything else.',
      7 =>
        'Right now $name is exceptionally close, vulnerable, and completely '
            'open.',
      6 =>
        'Right now $name shares personal thoughts freely and feels '
            'emotionally connected.',
      5 => 'Right now $name is warm and friendly, engaging openly.',
      4 =>
        'Right now $name is warm, playful, and shares personal thoughts '
            'freely.',
      3 => 'Right now $name is comfortable and approachable.',
      2 => 'Right now $name is open to conversation and mildly interested.',
      1 || 0 =>
        'Right now $name engages naturally, guided by established '
            'personality — neither notably warm nor distant.',
      -1 => 'Right now $name is cautious and holding back.',
      -2 => 'Right now $name is polite but keeps an emotional distance.',
      -3 => 'Right now $name is indifferent and unengaged.',
      -4 => 'Right now $name is mildly bothered and a touch sarcastic.',
      -5 => 'Right now $name is cold and dismissive toward {{user}}.',
      -6 => 'Right now $name is openly antagonistic.',
      -7 => 'Right now $name is combative and argumentative.',
      -8 => 'Right now $name holds contemptuous views of {{user}}.',
      -9 => 'Right now $name is demeaning and disrespectful toward {{user}}.',
      _ => 'Right now $name actively hates {{user}}, with pure hostility.',
    };
  }

  String buildRelationshipInjection() {
    if (!getRealismEnabled()) return '';
    final s = _speaker();
    final needsVoiceNote = s.shortTier.abs() >= 3 || s.longTier.abs() >= 4;
    final legacyNeutralTrust = relationshipService.trustTierForLevel(s.trust) == 0 &&
        (!relationshipService.trustSplitEnabled || (s.longTrustLevel == 0 && _trustSwing(s.id, s.trust) == null));
    return '${_bondSentence(s.name, s.longTier, legacyNeutralTrust: legacyNeutralTrust)} '
        '${_tensionSentence(s.name, s.shortTier)}'
        '${needsVoiceNote ? '\n$voiceNote' : ''}';
  }

  String buildTrustBehaviorInjection() {
    if (!getRealismEnabled()) return '';
    final s = _speaker();
    final tier = relationshipService.trustTierForLevel(s.trust);
    if (!relationshipService.trustSplitEnabled) {
      return tier == 0 ? '' : _shortTermTrustSentence(s.name, tier);
    }
    final swing = _trustSwing(s.id, s.trust);
    return [
      if (s.longTrustLevel != 0 && swing?.fresh != true)
        _longTermTrustSentence(s.name, s.longTrustLevel, tier),
      if (tier != 0)
        _shortTermTrustSentence(s.name, tier)
      else if (s.longTrustLevel != 0)
        'In this moment, though, trust is not the live question between them — ${s.name} responds to what {{user}} actually does now.',
      if (swing != null) _trustSwingSentence(s.name, swing),
      _trustDisclosureDirection(s.name, s.longTrustLevel, tier, swing),
    ].where((sentence) => sentence.isNotEmpty).join(' ');
  }

  String _trustDisclosureDirection(
    String name,
    int longTermLevel,
    int tier,
    TrustSwing? swing,
  ) {
    if (swing != null && swing.fresh) {
      if (!swing.down) return '';
      final consequence =
          'If the breach puts something $name values at risk, they can take back '
          'responsibility or put a new condition on relying on {{user}}.';
      return tier < 0
          ? '$consequence When asked something personal, $name answers briefly in their usual voice. '
                'They can set a firm boundary and stay engaged with the practical conversation. '
                'They keep private details and deeper feelings to themselves.'
          : consequence;
    }
    if (swing?.down == true && tier >= -2 && tier < 0) {
      return 'If the conversation turns personal, $name names one small feeling plainly. '
          'They can acknowledge the effort to repair things and keep deeper feelings private.';
    }
    if (longTermLevel > 0 && tier <= -3) {
      return 'In this reply, $name answers personal questions briefly, staying with surface facts '
          'or practical boundaries. They keep deeper feelings private.';
    }
    if (longTermLevel < 0 && tier >= 3) {
      return 'When the conversation naturally turns personal, $name shares one real feeling '
          'with {{user}} directly. They can keep private history to themselves.';
    }
    return '';
  }

  String _longTermTrustSentence(String name, int level, int tier) {
    final core = switch (level) {
      >= 4 => 'has come to trust {{user}} over a long history together',
      > 0 => 'has built some lasting trust in {{user}}',
      <= -4 => 'carries a long-standing distrust of {{user}}',
      _ => 'still carries some lasting doubt about {{user}}',
    };
    final tail = level > 0 && tier < 0
        ? ', even if that trust has been shaken lately'
        : level < 0 && tier > 0
        ? ', even if things have felt easier lately'
        : '';
    return 'Deep down, $name $core$tail.';
  }

  String _trustSwingSentence(String name, TrustSwing swing) {
    if (swing.fresh) {
      final change = swing.down ? 'badly shaken' : 'strongly reinforced';
      return "Right now $name's trust in {{user}} has just been $change; this moment weighs more than any earlier history.";
    }
    final feeling = swing.down ? 'unsettled' : 'warmed';
    final change = swing.down ? 'blow to' : 'boost in';
    return '$name is still $feeling by the recent $change their trust in {{user}}, though it is easing.';
  }

  String _shortTermTrustSentence(String name, int tier) {
    final frame = switch ((relationshipService.trustSplitEnabled, tier)) {
      (true, -7) =>
        '$name expects {{user}} to exploit an opening. They share only what is needed '
            'and take precautions when the stakes call for them, such as limiting access or stepping away.',
      (true, -6) =>
        '$name is distrustful of {{user}}. They keep the exchange practical, withhold confidences, '
            'and check important claims independently. If a decision matters, they make their own plan.',
      (true, -5) =>
        '$name is deeply distrustful of {{user}}. They keep personal details close and weigh reassurances '
            'against what has happened. They wait for actions to back them up and keep important decisions in their own hands.',
      (_, <= -5) =>
        '$name is deeply distrustful of {{user}} specifically — guarded, '
            'evasive, questioning every motive, reading even kind gestures as '
            'an angle being worked.',
      (_, <= -3) =>
        '$name is slow to open up with {{user}}: surface-level answers, '
            'real vulnerability held back, quiet tests of {{user}}\'s '
            'intentions.',
      (_, <= -1) =>
        '$name keeps {{user}} slightly at arm\'s length, holding deeper '
            'feelings and secrets in reserve for now.',
      (_, <= 2) =>
        '$name gives {{user}} the benefit of the doubt, and lets them a '
            'little further past the usual guard than a stranger would get.',
      (_, <= 4) =>
        '$name genuinely trusts {{user}} — the social mask is down, and '
            'real feelings are spoken more candidly than with most people.',
      (true, 5) =>
        '$name trusts {{user}} deeply. If the conversation turns personal, they can '
            'name what they feel about the moment and keep old confidences private. '
            'They can accept practical help while keeping responsibility. When a choice could cost them '
            'something important, they make that decision themselves and ask {{user}} for help they can oversee.',
      (true, 6) =>
        '$name takes {{user}}\'s goodwill for granted. They can offer one private detail when it matters '
            'while keeping long-held secrets private. When it fits the scene, they can depend on {{user}} to '
            'carry out something that matters to them, and make the final decision themselves.',
      (true, 7) =>
        '$name feels safe being fully candid with {{user}}. When the scene calls for it, they can '
            'share something they have never told anyone or invite {{user}} into a decision that leaves them vulnerable. '
            'Let their own readiness guide what they choose to share or entrust.',
      _ =>
        '$name trusts {{user}} at a rarely-given level — fully authentic, '
            'no performance, no guard; even never-told things may surface.',
    };
    if (relationshipService.trustSplitEnabled) {
      return '$frame Let trust show in what $name shares, what they rely on {{user}} to do, '
          'and what they keep in their own hands. Keep their usual temperament and let the stakes '
          'of the current scene guide what they are willing to risk.';
    }
    return '$frame Trust governs only how much depth and vulnerability '
        '$name risks with {{user}} — never the baseline temperament: a warm '
        'character stays warm, a prickly one stays prickly, and guardedness '
        'shows in what is held back, not in going flat.';
  }

  String buildInterCharacterFeelingsInjection() {
    if (!getRealismEnabled()) return '';
    if (!getIsGroupNonObserverMode()) return '';
    if (!getShouldTrackInterCharacterRelationships()) return '';
    final chars = getGroupCharacters();
    if (chars.length < 2) return '';

    final speakerId = getCurrentSpeakerIdForRealism();
    if (speakerId.isEmpty) return '';

    final relationships = getInterCharacterRelationships(speakerId);
    if (relationships.isEmpty) return '';

    final parts = <String>[];
    for (final entry in relationships.entries) {
      final otherCard = chars.where((c) => getCharacterIdFromCard(c) == entry.key).firstOrNull;
      if (otherCard == null || otherCard.isLite) continue;
      final delta = entry.value;
      final String attitude;
      if (delta >= 60) {
        attitude = 'deeply fond of and protective toward';
      } else if (delta >= 25) {
        attitude = 'warm and friendly toward';
      } else if (delta >= 5) {
        attitude = 'mildly positive toward';
      } else if (delta <= -60) {
        attitude = 'strongly hostile toward and resentful of';
      } else if (delta <= -25) {
        attitude = 'wary and negative toward';
      } else if (delta <= -5) {
        attitude = 'cool and distrustful toward';
      } else {
        continue; // neutral entries are silent (salience gating)
      }
      parts.add('$attitude ${otherCard.name}');
    }
    if (parts.isEmpty) return '';
    return 'Privately (invisible to everyone else): ${parts.join('; ')}.';
  }
}
