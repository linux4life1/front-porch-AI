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

import 'package:front_porch_ai/services/chat/preference_scoring.dart';
import 'package:front_porch_ai/services/chat/realism_prompt_builder/realism_prompt_fragments.dart';

const kMinRelationshipDelta = -15;
const kMaxRelationshipDelta = 15;
const kMinTrustDelta = -200;
const kMaxTrustDelta = 50;
const kMinArousalDelta = -25;
const kMaxArousalDelta = 25;

class RealismPromptBuilder {
  RealismPromptBuilder._();

  static const int kDossierBudget = 2000;
  static const int _personalityCap = 900;
  static const int _growthCap = 400;

  static String characterDossier({required String name, required String personality, required String description, String growth = ''}) {
    final p = personality.trim();
    final d = description.trim();
    final g = growth.trim();
    if (p.isEmpty && d.isEmpty && g.isEmpty) return '';

    var remaining = kDossierBudget;
    final parts = <String>[];

    if (p.isNotEmpty) {
      final t = RealismPromptFragments.trimTo(p, _personalityCap < remaining ? _personalityCap : remaining);
      parts.add(t);
      remaining -= t.length;
    }

    String growthPart = '';
    if (g.isNotEmpty && remaining > 120) {
      growthPart = RealismPromptFragments.trimTo(g, _growthCap < remaining ? _growthCap : remaining, fromEnd: true);
      remaining -= growthPart.length;
    }

    if (d.isNotEmpty && remaining > 120) {
      parts.add(RealismPromptFragments.trimTo(d, remaining));
    }

    if (growthPart.isNotEmpty) {
      parts.add('How $name has genuinely changed through recent interactions (this builds on, not replaces, who they are):\n$growthPart');
    }

    return 'Who $name is — judge every reaction through this; it outranks any generic norm:\n'
        '"""\n${parts.join('\n\n')}\n"""\n\n';
  }

  static String standingContext({
    required String charName,
    required String userName,
    required String shortTermTier,
    required String longTermTier,
    required String trustTier,
    required int trustLevel,
    int trustLimit = 100,
    String emotion = '',
    String emotionIntensity = '',
    String posture = '',
    String emotionCause = '',
    int emotionHeldTurns = 0,
  }) {
    final held = emotionHeldTurns >= 5
        ? ', and it has held for a while now'
        : emotionHeldTurns >= 2
        ? ', and it has held for the last few exchanges'
        : '';
    final emo = emotion.isNotEmpty
        ? ' $charName\'s current mood: $emotion${emotionIntensity.isNotEmpty ? ' ($emotionIntensity)' : ''}'
              '${emotionCause.isNotEmpty ? ', because $emotionCause' : ''}$held. '
              'Keep that mood unless this turn genuinely moves it; a strong '
              'feeling eases over several exchanges, it does not vanish in one.'
        : '';
    final pos = posture.isNotEmpty ? ' Position: "$posture".' : '';
    return 'Where things stand between $charName and $userName: short-term tension "$shortTermTier", '
        'long-term bond "$longTermTier", trust "$trustTier" ($trustLevel/$trustLimit).$emo$pos\n'
        'Weigh this turn against that standing — intimacy that fits a devoted bond is overstepping '
        'from a near-stranger, and a guarded character thaws in inches, not leaps.\n\n';
  }

  static String emotionLabelConstraint(List<String> labels) =>
      labels.isEmpty ? '' : 'You MUST choose EXACTLY ONE of these labels: ${labels.join(", ")}. No other words allowed.';

  static String preferencesBlock({
    required String charName,
    List<String> likes = const [],
    List<String> dislikes = const [],
    List<String> intimateInto = const [],
    List<String> intimateNotInto = const [],
    bool intimateAgency = false,
  }) => PreferenceScoring.block(
    charName: charName,
    likes: likes,
    dislikes: dislikes,
    intimateInto: intimateInto,
    intimateNotInto: intimateNotInto,
    intimateAgency: intimateAgency,
  );

  static List<({String text, int progress})> openAmbitions(List<({String text, int progress})> ambitions) => [
    for (final a in ambitions)
      if (a.progress < 100) a,
  ];

  static String? resolveServedAmbition(String? raw, List<({String text, int progress})> ambitions) {
    if (raw == null) return null;
    final text = raw.trim();
    if (text.isEmpty || text.toLowerCase().contains('none')) return null;
    final m = RegExp(r'\d+').firstMatch(text);
    if (m == null) return null;
    final idx = int.parse(m.group(0)!);
    final open = openAmbitions(ambitions);
    if (idx < 1 || idx > open.length) return null;
    return open[idx - 1].text;
  }

  static String judgePrefix({
    required String charName,
    required String userName,
    required String dossier,
    required String standing,
    String preferences = '',
    List<({String text, int progress})> ambitions = const [],
  }) =>
      'You are the private inner voice of $charName in a roleplay with '
      '$userName — the one who knows how each moment truly lands for them, '
      'what they feel, and what they want.\n\n'
      '$dossier'
      '$standing'
      '${RealismPromptFragments.ambitionRoster(ambitions)}'
      '${RealismPromptFragments.subjectivityFrame(charName, userName, preferences)}';

  static String relationshipEvalPrompt({
    required String charName,
    required String userName,
    required String dossier,
    required String standing,
    required String recent,
    String preferences = '',
    List<({String text, int progress})> ambitions = const [],
    bool toolsMode = false,
  }) =>
      '${judgePrefix(charName: charName, userName: userName, dossier: dossier, standing: standing, preferences: preferences, ambitions: ambitions)}'
      'Score how this exchange truly landed for $charName. Evaluate:\n'
      '${RealismPromptFragments.bondSection(charName, userName)}'
      '${RealismPromptFragments.trustSection(charName, userName)}'
      '\n'
      '${RealismPromptFragments.recentBlock(recent)}'
      '${toolsMode ? RealismPromptFragments.toolInstruction('report_relationship') : RealismPromptFragments.jsonInstruction(const ['relationship_delta', 'bond_reason', 'trust_delta', 'trust_reason'])}';

  static String emotionalEvalPrompt({
    required String charName,
    required String userName,
    required String dossier,
    required String standing,
    required String recent,
    required bool arousalEnabled,
    required int arousalLevel,
    int refractoryMinutesLeft = 0,
    bool clockRunning = true,
    bool refractorySoft = false,
    int warmthTailMinutes = 0,
    bool mutualOpening = false,
    bool pcdActive = false,
    List<String> allowedEmotionLabels = const [],
    String preferences = '',
    List<({String text, int progress})> ambitions = const [],
    bool toolsMode = false,
    bool heatEnabled = true,
  }) =>
      '${judgePrefix(charName: charName, userName: userName, dossier: dossier, standing: standing, preferences: preferences, ambitions: ambitions)}'
      'Name what $charName truly feels right now. Evaluate:\n'
      '${RealismPromptFragments.emotionSection(charName, allowedEmotionLabels, userName: userName, pcdActive: pcdActive)}'
      '${arousalEnabled ? RealismPromptFragments.arousalSection(charName, userName, arousalLevel, refractoryMinutesLeft, clockRunning, refractorySoft: refractorySoft, warmthTailMinutes: warmthTailMinutes, mutualOpening: mutualOpening, heatOn: heatEnabled) : ''}'
      '\n'
      '${RealismPromptFragments.recentBlock(recent)}'
      '${RealismPromptFragments.moodFocus(charName)}'
      '${toolsMode ? RealismPromptFragments.toolInstruction('report_emotional_state') : RealismPromptFragments.jsonInstruction([
              'emotion',
              'emotion_intensity',
              'emotion_cause',
              'emotion_change',
              if (arousalEnabled) ...['arousal_delta', 'arousal_reason', if (heatEnabled) 'contact'],
            ])}';

  static String narrativeEvalPrompt({
    required String charName,
    required String userName,
    required String dossier,
    required String recent,
    String standing = '',
    String preferences = '',
    String? primaryObjective,
    List<({String text, int progress})> ambitions = const [],
    List<String> openGoals = const [],
    List<String> recentEnded = const [],
    bool toolsMode = false,
  }) =>
      '${judgePrefix(charName: charName, userName: userName, dossier: dossier, standing: standing, preferences: preferences, ambitions: ambitions)}'
      'Judge what $charName now wants and what lingers with them — both must '
      'fit who they are (their ambitions, wounds, and style), '
      'not generic story beats. Evaluate:\n'
      '${RealismPromptFragments.objectiveSection(charName, userName, primaryObjective, ambitions, openGoals: openGoals, recentEnded: recentEnded)}'
      '${RealismPromptFragments.fixationSection(charName)}'
      '\n'
      '${RealismPromptFragments.recentBlock(recent)}'
      '${toolsMode ? RealismPromptFragments.toolInstruction('report_narrative') : RealismPromptFragments.jsonInstruction(['proposed_objective', if (RealismPromptFragments.ambitionRoster(ambitions).isNotEmpty) 'serves_ambition', 'fixation_topic'])}';

  static String oneShotEvalPrompt({
    required String charName,
    required String userName,
    required String dossier,
    required String standing,
    required String recent,
    required bool arousalEnabled,
    required int arousalLevel,
    int refractoryMinutesLeft = 0,
    bool clockRunning = true,
    bool refractorySoft = false,
    int warmthTailMinutes = 0,
    bool mutualOpening = false,
    bool pcdActive = false,
    List<String> allowedEmotionLabels = const [],
    String? primaryObjective,
    List<({String text, int progress})> ambitions = const [],
    List<String> openGoals = const [],
    List<String> recentEnded = const [],
    String preferences = '',
    bool toolsMode = false,
    bool heatEnabled = true,
  }) =>
      '${judgePrefix(charName: charName, userName: userName, dossier: dossier, standing: standing, preferences: preferences, ambitions: ambitions)}'
      'Score how this exchange truly landed for $charName across every '
      'dimension below. Evaluate ALL of the following at once:\n'
      '${RealismPromptFragments.bondSection(charName, userName)}'
      '${RealismPromptFragments.trustSection(charName, userName)}'
      '${RealismPromptFragments.emotionSection(charName, allowedEmotionLabels, userName: userName, pcdActive: pcdActive)}'
      '${arousalEnabled ? RealismPromptFragments.arousalSection(charName, userName, arousalLevel, refractoryMinutesLeft, clockRunning, refractorySoft: refractorySoft, warmthTailMinutes: warmthTailMinutes, mutualOpening: mutualOpening, bondScoredHere: true, heatOn: heatEnabled) : ''}'
      '${RealismPromptFragments.objectiveSection(charName, userName, primaryObjective, ambitions, openGoals: openGoals, recentEnded: recentEnded)}'
      '${RealismPromptFragments.fixationSection(charName)}'
      '${RealismPromptFragments.reasonSection()}'
      '\n'
      '${RealismPromptFragments.recentBlock(recent)}'
      '${RealismPromptFragments.moodFocus(charName)}'
      '${toolsMode ? RealismPromptFragments.toolInstruction('report_realism') : RealismPromptFragments.jsonInstruction([
              'relationship_delta',
              'bond_reason',
              'trust_delta',
              'trust_reason',
              'emotion',
              'emotion_intensity',
              'emotion_cause',
              'emotion_change',
              if (arousalEnabled) ...['arousal_delta', 'arousal_reason', if (heatEnabled) 'contact'],
              'proposed_objective',
              if (RealismPromptFragments.ambitionRoster(ambitions).isNotEmpty) 'serves_ambition',
              'fixation_topic',
              'reason',
            ])}';
}
