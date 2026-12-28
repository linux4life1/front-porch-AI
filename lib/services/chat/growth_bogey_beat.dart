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
    bool toolsMode = false,
  }) {
    final roster = [
      for (var i = 0; i < flaws.length; i++) '${i + 1}. ${flaws[i].trim()}',
    ].join('\n');
    final beat = stagedFlaw == null
        ? ''
        : '"beat": the reply just written was asked to let '
              '"${stagedFlaw.trim()}" show in this story. Did it show and cost '
              '$charName something ("faltered")? Did the moment come and '
              '$charName meet it, on the page, in the reply ("held")? Or is '
              'there nothing to judge ("$kNone")?\n';
    return 'You are tracking the flaws of $charName in an ongoing story.\n'
        'Flaws on record:\n$roster\n\n'
        'Recent conversation:\n$recent\n\n'
        'Look at the LAST line from the other person and answer:\n'
        '"hook": the number of the flaw that line gives a real chance to '
        'show. A compliment invites a flaw about compliments. A test, a dare, '
        'or an order invites a flaw about tests. An attempt still unfinished '
        'invites a flaw about cutting in or making them do it again. A place '
        'or a task invites a flaw about that place or task. Name the flaw '
        'when that opening is in the line. Do not answer "$kNone" only '
        'because the flaw is already who $charName is. Use "$kNone" only '
        'when the line opens none of the flaws.\n'
        '"why": at most eight words naming that opening, or "$kNone".\n'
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
