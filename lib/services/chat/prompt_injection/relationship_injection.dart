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
  final Map<String, int> Function(String speakerId) getInterCharacterRelationships;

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
  });

  static const String voiceNote =
      'Express this through the character\'s own personality and voice — '
      'warmth from a harsh, guarded, or dominant character surfaces in THEIR '
      'fashion (grudging, teasing, subtle acts of care), never as generic '
      'sweetness that erases who they are.';

  ({String name, int longTier, int shortTier, int trustTier}) _speaker() {
    if (getIsGroupNonObserverMode()) {
      final id = getCurrentSpeakerIdForRealism();
      final chars = getGroupCharacters();
      final card = chars.where((c) => getCharacterIdFromCard(c) == id).firstOrNull;
      return (
        name: card?.name ?? 'the character',
        longTier: getGroupInt(id, 'longTermTier'),
        shortTier: getGroupInt(id, 'relationshipTier'),
        trustTier: relationshipService.calculateTier(getGroupInt(id, 'trust')),
      );
    }
    return (
      name: getActiveCharacter()?.name ?? 'the character',
      longTier: relationshipService.longTermTier,
      shortTier: relationshipService.relationshipTier,
      trustTier: relationshipService.trustTier,
    );
  }

  String _bondSentence(String name, int longTier, int trustTier) {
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
    if (trustTier == 0 && bondIsNeutral) {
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
    return '${_bondSentence(s.name, s.longTier, s.trustTier)} '
        '${_tensionSentence(s.name, s.shortTier)}'
        '${needsVoiceNote ? '\n$voiceNote' : ''}';
  }

  String buildTrustBehaviorInjection() {
    if (!getRealismEnabled()) return '';
    final s = _speaker();
    if (s.trustTier == 0) return '';
    final name = s.name;

    String frame;
    if (s.trustTier <= -5) {
      frame =
          '$name is deeply distrustful of {{user}} specifically — guarded, '
          'evasive, questioning every motive, reading even kind gestures as '
          'an angle being worked.';
    } else if (s.trustTier <= -3) {
      frame =
          '$name is slow to open up with {{user}}: surface-level answers, '
          'real vulnerability held back, quiet tests of {{user}}\'s '
          'intentions.';
    } else if (s.trustTier <= -1) {
      frame =
          '$name keeps {{user}} slightly at arm\'s length, holding deeper '
          'feelings and secrets in reserve for now.';
    } else if (s.trustTier <= 2) {
      frame =
          '$name gives {{user}} the benefit of the doubt, and lets them a '
          'little further past the usual guard than a stranger would get.';
    } else if (s.trustTier <= 4) {
      frame =
          '$name genuinely trusts {{user}} — the social mask is down, and '
          'real feelings are spoken more candidly than with most people.';
    } else {
      frame =
          '$name trusts {{user}} at a rarely-given level — fully authentic, '
          'no performance, no guard; even never-told things may surface.';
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
