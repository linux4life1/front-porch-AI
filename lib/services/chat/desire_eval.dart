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

/// Scores only physical desire for a directed speaker while the user is off
/// stage. Afterglow's normal desire judge rides on the emotional eval, which
/// is held during Director Mode together with bond, trust and mood.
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
    required bool toolsMode,
  }) =>
      'You are the private body-awareness of $charName in a roleplay scene. '
      '$userName is off stage: the scene is driven by the Director\'s stage directions, '
      'narration, and the other characters; $userName is not present and does not act in it.\n\n'
      '$dossier'
      '${preferences.isEmpty ? '' : '$preferences\n'}'
      'Score ONLY how the scene just shown changes $charName\'s physical desire this turn. '
      'Do not score mood, bond, trust, or anything else.\n'
      '${RealismPromptFragments.arousalSection(charName, userName, arousalLevel, refractoryMinutesLeft, clockRunning, refractorySoft: refractorySoft, warmthTailMinutes: warmthTailMinutes, heatOn: heatEnabled, directorScene: true)}'
      '\n${RealismPromptFragments.recentBlock(recent)}'
      '${toolsMode ? RealismPromptFragments.toolInstruction(kDesireTool) : RealismPromptFragments.jsonInstruction(['arousal_delta', 'arousal_reason', if (heatEnabled) 'contact'])}';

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
  }) async {
    try {
      return await fire(
        debugLabel: kDesireTool,
        tools: tools,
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
          toolsMode: toolsMode,
        ),
      );
    } catch (e) {
      debugPrint('[Afterglow] desire check failed: $e');
      return null;
    }
  }
}
