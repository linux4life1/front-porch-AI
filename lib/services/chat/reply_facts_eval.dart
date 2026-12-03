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

import 'package:front_porch_ai/services/chat/climax_eval.dart';
import 'package:front_porch_ai/services/chat/pockets.dart';
import 'package:front_porch_ai/services/chat/pockets_eval.dart';
import 'package:front_porch_ai/services/chat/realism_tools.dart';
import 'package:front_porch_ai/services/chat/time_service.dart';
import 'package:front_porch_ai/services/chat/time_service/scene_time_evaluator.dart';

class ReplyFactsEval {
  final Future<String?> Function({
    required String debugLabel,
    required List<Map<String, dynamic>> tools,
    required String Function({required bool toolsMode}) buildPrompt,
  })
  fire;

  const ReplyFactsEval({required this.fire});

  static const kReplyFactsTool = kReplyFactsToolName;

  static String buildPrompt({
    required String charName,
    required String reply,
    required String recentExchange,
    required bool toolsMode,
    required bool askClimax,
    Pockets? pockets,
    List<String> others = const [],
    bool askPosture = false,
    String emotionCtx = '',
    String postureCtx = '',
    String displayClock = '',
    String physiology = '',
  }) {
    final askPockets = pockets != null;
    final keys = [
      if (askClimax) ...['"is_climax"', '"refractory_turns"', '"user_climaxed"'],
      if (askPockets) '"inventory_ops" (an array)',
      if (askPosture) '"posture"',
    ];
    return 'Answer each of the independent bookkeeping questions below about '
        '$charName\'s latest reply. They are separate records — answer all of '
        'them.\n\n'
        '${askPockets ? '${PocketsEval.wardrobeContext(charName, pockets)}${PocketsEval.opsRubric(others: others)}' : ''}'
        '${askClimax ? ClimaxEval.rubric(charName, physiology) : ''}'
        '${askPosture ? SceneTimeEvaluator.postureQuestion(charName: charName, emotionCtx: emotionCtx, postureCtx: postureCtx, displayClock: displayClock) : ''}'
        'The reply:\n$reply\n\n'
        '${recentExchange.trim().isEmpty ? '' : 'Recent exchange for context:\n$recentExchange\n\n'}'
        '${toolsMode ? 'Report by calling the $kReplyFactsTool tool. Use ONLY the tool — no plain-text reply.' : 'Respond with ONLY a flat JSON object containing ${keys.join(', ')}. '
                  'Do NOT use markdown code blocks — return raw JSON only.'}';
  }

  Future<String?> fetch({
    required String charName,
    required String reply,
    required String recentExchange,
    required bool askClimax,
    Pockets? pockets,
    List<String> others = const [],
    bool askPosture = false,
    String emotionCtx = '',
    String postureCtx = '',
    String displayClock = '',
    String physiology = '',
  }) async {
    if (reply.trim().isEmpty) return null;
    try {
      return await fire(
        debugLabel: 'reply_facts',
        tools: kReplyFactsToolsFor(askClimax: askClimax, askPockets: pockets != null, askPosture: askPosture),
        buildPrompt: ({required bool toolsMode}) => buildPrompt(
          charName: charName,
          reply: reply,
          recentExchange: recentExchange,
          toolsMode: toolsMode,
          askClimax: askClimax,
          pockets: pockets,
          others: others,
          askPosture: askPosture,
          emotionCtx: emotionCtx,
          postureCtx: postureCtx,
          displayClock: displayClock,
          physiology: physiology,
        ),
      );
    } catch (e) {
      debugPrint('[ReplyFacts] fused eval failed, passes skip this turn: $e');
      return null;
    }
  }
}
