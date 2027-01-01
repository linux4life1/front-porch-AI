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

import 'package:front_porch_ai/services/chat/bogey_roll.dart';
import 'package:front_porch_ai/services/chat/realism_tools.dart';

abstract final class BogeyBeat {
  static const String kNone = 'none';

  static const int kWindow = 4;

  static String prompt({
    required String charName,
    required List<String> flaws,
    required String recent,
    String? stagedFlaw,
    String? priorReply,
    bool checkContext = false,
    bool toolsMode = false,
  }) {
    final roster = [
      for (var i = 0; i < flaws.length; i++) '${i + 1}. ${flaws[i].trim()}',
    ].join('\n');
    final beat = stagedFlaw == null
        ? '"beat": "$kNone". There is no previous test.\n'
        : '"beat": separately judge ONLY $charName’s previous reply '
              'for "${stagedFlaw.trim()}". '
              '${priorReply == null ? '' : 'Reply to judge: "$priorReply"\n'}'
              'Choose "faltered" if the flaw changed a choice at a cost, '
              '"held" if $charName visibly resisted the impulse, or "$kNone" '
              'if neither happened. Silence is not resistance.\n';
    return 'You are tracking the flaws of $charName in an ongoing story.\n'
        'Available flaws for the NEXT reply:\n${roster.isEmpty ? "(none)" : roster}\n\n'
        'Recent conversation:\n$recent\n\n'
        '"hook": which ONE available flaw is put to the test by the '
        'latest exchange? A compliment invites a flaw about compliments '
        'if accepting praise matters now. Look for a decision, temptation '
        'or pressure that could change what $charName does next. A shared '
        'keyword, a passing mention or a resolved problem is insufficient. '
        '${checkContext ? 'Also check for an earlier unresolved pressure still affecting this choice. ' : ''}'
        'Give its number or "$kNone" if none fits. Never invent a trigger.\n'
        '"why": in eight words, name the concrete pressure already in the '
        'scene, without predicting an outcome, or "$kNone".\n'
        '$beat\n'
        '${toolsMode ? 'Report by calling the $kBogeyBeatToolName tool. Use '
                  'ONLY the tool — no plain-text reply.' : 'Respond with ONLY valid JSON. hook is a flaw '
                  'number or "$kNone". why names the opening or "$kNone". '
                  'beat is "faltered", "held", or "$kNone".'}';
  }

  static String parseSituation(String text) {
    final m = RegExp(r'"why"\s*:\s*"([^"]*)"').firstMatch(text);
    final why = m?.group(1)?.trim() ?? '';
    return why.isEmpty || why.toLowerCase() == kNone ? '' : why;
  }

  static int? parseHook(String text) {
    final m = RegExp(r'"hook"\s*:\s*"?(\d+)"?').firstMatch(text);
    final n = int.tryParse(m?.group(1) ?? '');
    return (n == null || n < 1) ? null : n;
  }

  static BogeyOutcome? parseOutcome(String text) {
    final m = RegExp(r'"beat"\s*:\s*"([A-Za-z_]+)"').firstMatch(text);
    return switch (m?.group(1)?.toLowerCase().trim()) {
      'faltered' => BogeyOutcome.faltered,
      'held' => BogeyOutcome.held,
      _ => null,
    };
  }
}
