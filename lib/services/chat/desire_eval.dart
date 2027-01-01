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

import 'package:front_porch_ai/services/chat/realism_prompt_builder/realism_prompt_fragments.dart';
import 'package:front_porch_ai/services/chat/realism_tools.dart';

/// Scores a directed speaker's mood from the scene while the user is off
/// stage, plus physical desire when Afterglow is allowed for that speaker.
/// Bond, trust and fixation stay held.
class DesireEval {
  const DesireEval({required this.fire});

  final Future<String?> Function({
    required String debugLabel,
    required List<Map<String, dynamic>> tools,
    required String Function({required bool toolsMode}) buildPrompt,
  })
  fire;

  static const String kDesireTool = kDesireToolName;
  static List<Map<String, dynamic>> get tools => kDesireEvalTools;

  static List<Map<String, dynamic>> toolsFor({required bool scoreDesire}) =>
      kDesireEvalToolsFor(scoreDesire: scoreDesire);

  static String buildPrompt({
    required String charName,
    required String userName,
    required String dossier,
    required String preferences,
    required String recent,
    required int arousalLevel,
    required int refractoryMinutesLeft,
    required bool clockRunning,
    required bool refractorySoft,
    required int warmthTailMinutes,
    required bool heatEnabled,
    required bool scoreDesire,
    required bool toolsMode,
  }) =>
      'You are the private body-awareness and inner voice of $charName in a '
      'roleplay scene. $userName is off stage: the scene is driven by the '
      'Director\'s stage directions, narration, and the other characters; '
      '$userName is not present and does not act in it.\n\n'
      '$dossier'
      '${preferences.isEmpty ? '' : '$preferences\n'}'
      'Score how the scene just shown moves $charName this turn. '
      '${scoreDesire ? 'Score $charName\'s mood and how the scene shifts their physical desire.' : 'Score $charName\'s mood. Do not score physical desire this turn.'}\n'
      '${RealismPromptFragments.emotionSection(charName, const [], userName: userName)}'
      '${scoreDesire ? RealismPromptFragments.arousalSection(charName, userName, arousalLevel, refractoryMinutesLeft, clockRunning, refractorySoft: refractorySoft, warmthTailMinutes: warmthTailMinutes, heatOn: heatEnabled, directorScene: true) : ''}'
      'Do not score bond, trust, fixation, or objectives - those stay held.\n'
      '\n${RealismPromptFragments.recentBlock(recent)}'
      '${RealismPromptFragments.moodFocus(charName)}'
      '${toolsMode ? RealismPromptFragments.toolInstruction(kDesireTool) : RealismPromptFragments.jsonInstruction([
              'emotion',
              'emotion_intensity',
              'emotion_cause',
              'emotion_change',
              if (scoreDesire) ...['arousal_delta', 'arousal_reason', if (heatEnabled) 'contact'],
            ])}';

  Future<String?> detect({
    required String charName,
    required String userName,
    required String dossier,
    required String preferences,
    required String recent,
    required int arousalLevel,
    required int refractoryMinutesLeft,
    required bool clockRunning,
    required bool refractorySoft,
    required int warmthTailMinutes,
    required bool heatEnabled,
    required bool scoreDesire,
  }) async {
    try {
      return await fire(
        debugLabel: kDesireTool,
        tools: toolsFor(scoreDesire: scoreDesire),
        buildPrompt: ({required bool toolsMode}) => buildPrompt(
          charName: charName,
          userName: userName,
          dossier: dossier,
          preferences: preferences,
          recent: recent,
          arousalLevel: arousalLevel,
          refractoryMinutesLeft: refractoryMinutesLeft,
          clockRunning: clockRunning,
          refractorySoft: refractorySoft,
          warmthTailMinutes: warmthTailMinutes,
          heatEnabled: heatEnabled,
          scoreDesire: scoreDesire,
          toolsMode: toolsMode,
        ),
      );
    } catch (e) {
      debugPrint('[Afterglow] director state check failed: $e');
      return null;
    }
  }
}
