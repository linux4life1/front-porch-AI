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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/realism_tools.dart';

class ClimaxEval {
  final Future<String?> Function({
    required String debugLabel,
    required List<Map<String, dynamic>> tools,
    required String Function({required bool toolsMode}) buildPrompt,
  })
  fire;

  const ClimaxEval({required this.fire});

  static const kClimaxTool = kClimaxToolName;
  static List<Map<String, dynamic>> get tools => kClimaxEvalTools;

  static String rubric(String charName, [String physiology = '']) =>
      'CLIMAX DETECTION — "is_climax": true ONLY when $charName THEMSELVES '
      'reaches sexual orgasm / release in THIS scene — i.e. the text explicitly '
      'narrates their own climax (coming, finishing, a shuddering or spasming '
      'release, crying out as they tip over the edge, gushing/ejaculating, '
      'going limp or boneless right after the peak). High arousal, being '
      '"close", edging, begging, grinding, foreplay, or ONLY the partner/user '
      'climaxing are NOT a climax for $charName — answer false in those cases.\n'
      '${physiology.isEmpty ? '' : 'Who $charName is — use their traits to decide the cooldown:\n"$physiology"\n'}'
      'When (and only when) "is_climax" is true, also give "refractory_turns" '
      'as an int from 0 to 12 (each is about 15 minutes of story time) for how '
      'long the post-orgasm cooldown should last. A quick climax runs shorter '
      'than a drawn-out or repeated one; a highly sexual character recovers '
      'fast, a reserved one slowly. 0 is a valid, common answer — a character '
      'who could easily go again needs no cooldown. When false, 0.\n'
      '"user_climaxed": true only if the user ALSO climaxed in this reply — '
      'judge it on its own line of the text, independent of your is_climax '
      'answer (both true, either one, or neither are all normal). When '
      'unsure, false.\n\n';

  static String physiologyFor(CharacterCard? card) {
    if (card == null) return '';
    final ext = card.frontPorchExtensions;
    final parts = <String>[
      if ((ext?.intimateInto ?? const []).isNotEmpty) 'Into: ${ext!.intimateInto.join('; ')}',
      if ((ext?.intimateNotInto ?? const []).isNotEmpty) 'Not into: ${ext!.intimateNotInto.join('; ')}',
      if (card.personality.trim().isNotEmpty)
        card.personality.trim()
      else if (card.description.trim().isNotEmpty)
        card.description.trim(),
    ];
    final joined = parts.join('\n');
    return joined.length > 600 ? joined.substring(0, 600) : joined;
  }

  static String buildPrompt({
    required String charName,
    required String reply,
    required String recentExchange,
    required bool toolsMode,
    String physiology = '',
  }) =>
      'Read the scene below and answer one question about $charName.\n\n'
      '${rubric(charName, physiology)}'
      'The scene:\n$reply\n\n'
      '${recentExchange.trim().isEmpty ? '' : 'Recent exchange for context:\n$recentExchange\n\n'}'
      '${toolsMode ? 'Report by calling the $kClimaxTool tool. Use ONLY the tool — no plain-text reply.' : 'Respond with ONLY a flat JSON object containing "is_climax", '
                '"refractory_turns", and "user_climaxed". Do NOT use markdown '
                'code blocks — raw JSON only.'}';

  static int? parseRefractory(String? raw) {
    if (raw == null) return null;
    final m = RegExp(r'"is_climax"\s*:\s*"?(true|false)"?', caseSensitive: false).firstMatch(raw);
    if (m == null || m.group(1)!.toLowerCase() != 'true') return null;
    final t = RegExp(r'"refractory_turns"\s*:\s*"?(-?\d+)"?').firstMatch(raw);
    return (int.tryParse(t?.group(1) ?? '') ?? 5).clamp(0, 12);
  }

  static bool parseUserClimaxed(String? raw) {
    if (raw == null) return false;
    final m = RegExp(r'"user_climaxed"\s*:\s*"?(\w+)"?', caseSensitive: false).firstMatch(raw);
    final v = m?.group(1)?.toLowerCase();
    return v == 'true' || v == 'yes';
  }

  Future<({int turns, bool userClimaxed})?> detect({
    required String charName,
    required String reply,
    String recentExchange = '',
    String physiology = '',
  }) async {
    if (reply.trim().isEmpty) return null;
    try {
      final raw = await fire(
        debugLabel: 'climax',
        tools: tools,
        buildPrompt: ({required bool toolsMode}) => buildPrompt(
          charName: charName,
          reply: reply,
          recentExchange: recentExchange,
          toolsMode: toolsMode,
          physiology: physiology,
        ),
      );
      final turns = parseRefractory(raw);
      if (turns == null) return null;
      return (turns: turns, userClimaxed: parseUserClimaxed(raw));
    } catch (e) {
      debugPrint('[Afterglow] climax check failed, no cooldown started: $e');
      return null;
    }
  }
}
