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

/// The bogey beat judge: one small call that reads the story and answers two
/// questions about a character's flaws (docs/design/boons-and-bogies.md §6).
///
/// - **hook** — which flaw, if any, does the situation in the last message
///   give a real chance to show? This is the trigger: a ninja sneaking into a
///   fortress invites "loud footsteps", and a flaw nobody has tested stays
///   quiet for as long as the story leaves it alone.
/// - **beat** — how did the flaw staged in the previous reply actually land?
///   This is the only thing that moves the ladder, so a scene that keeps
///   visiting a flaw no longer crowns it by exposure.
///
/// One call carries both because both read the same window, and that call is
/// the whole cost of a plot-driven trigger: nothing accrues per reply and no
/// counter decides a flaw's moment. Both transports are first-class: the
/// native arm sends [kBogeyBeatEvalTools] and reads the tool call, the text
/// floor parses the same three fields out of the JSON.
abstract final class BogeyBeat {
  /// The judge's explicit "nothing here" answer, and the value a flaw-free
  /// turn is expected to return. Absent and this are read the same way, so a
  /// model that skips a field cannot invent a trigger.
  static const String kNone = 'none';

  /// How much of the story the judge is shown. Two replies and their lines
  /// are enough to see a situation and to judge the beat that was asked for;
  /// a wider window buys nothing and bills for everything.
  static const int kWindow = 4;

  /// The judge's prompt. [flaws] is the roster in the exact order the caller
  /// built from [BogeyRoll.rollable], because the answer is a roster number.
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
        '"hook": the number of the flaw that line\'s situation gives a real '
        'chance to show — the place, the task, or the pressure of that exact '
        'moment invites it. Name a flaw only when the situation is plainly '
        'there; a flaw that is merely true of $charName is not invited. Use '
        '"$kNone" when nothing fits.\n'
        '"why": at most eight words naming that situation in plain words '
        '("the narrow ledge above the moat"), or "$kNone" with no hook.\n'
        '$beat\n'
        '${toolsMode ? 'Report by calling the $kBogeyBeatToolName tool. Use '
              'ONLY the tool — no plain-text reply.'
              : 'Respond with ONLY valid JSON: {"hook": "$kNone", '
              '"why": "$kNone", "beat": "$kNone"}'}';
  }

  /// The situation the judge named, for the injected beat. "none", an empty
  /// string and a missing field all mean it gave no reason, and the caller
  /// then stages the flaw without one.
  static String parseSituation(String text) {
    final m = RegExp(r'"why"\s*:\s*"([^"]*)"').firstMatch(text);
    final why = m?.group(1)?.trim() ?? '';
    return why.isEmpty || why.toLowerCase() == kNone ? '' : why;
  }

  /// The roster number the judge invited (1-based), or null: "none", a
  /// non-number, zero, and a missing field all mean the story offered
  /// nothing. Out-of-range is the caller's to reject against its own roster.
  static int? parseHook(String text) {
    final m = RegExp(r'"hook"\s*:\s*"?(\d+)"?').firstMatch(text);
    final n = int.tryParse(m?.group(1) ?? '');
    return (n == null || n < 1) ? null : n;
  }

  /// The verdict on the previous beat, or null when the judge gave nothing
  /// judgeable. A null holds the tally exactly as it is: an unknown outcome
  /// never guesses a flaw up or wears it down.
  static BogeyOutcome? parseOutcome(String text) {
    final m = RegExp(r'"beat"\s*:\s*"([A-Za-z_]+)"').firstMatch(text);
    return switch (m?.group(1)?.toLowerCase().trim()) {
      'faltered' => BogeyOutcome.faltered,
      'held' => BogeyOutcome.held,
      _ => null,
    };
  }
}
