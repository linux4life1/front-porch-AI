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

import 'dart:math';

import 'package:front_porch_ai/database/database.dart' show GrowthRingData;
import 'package:front_porch_ai/services/chat/growth_boons_bogies.dart';
import 'package:front_porch_ai/services/chat/pressure_roll.dart';

typedef BogeyGauge = ({int pressure, int cooldown});

typedef BogeyStaging = ({int? staged, List<BogeyGauge> after});

enum BogeyOutcome { faltered, held }

class BogeyRoll {
  BogeyRoll._();

  static const int cooldownMin = 2;
  static const int cooldownMax = 4;

  static const int heatPerBeat = 25;

  static const int pressureCap = 100;

  static const int kMasterFalterRun = 3;

  static int cooldownAfterStaging(Random random) =>
      PressureRoll.cooldownAfterFire(min: cooldownMin, max: cooldownMax, random: random);

  static bool mayStageWorn({required bool quiet, required bool highStakes}) => !quiet || highStakes;

  static BogeyStaging stage({
    required List<BogeyGauge> gauges,
    required List<bool> hooked,
    required List<bool> stageable,
    required List<int> chancePercents,
    required Random random,
  }) {
    final invited = <int>[];
    for (var i = 0; i < gauges.length; i++) {
      if (gauges[i].cooldown > 0) continue;
      if (i >= hooked.length || !hooked[i]) continue;
      if (i >= stageable.length || !stageable[i]) continue;
      final hold = i < chancePercents.length ? chancePercents[i] : 100;
      if (hold < 100 && random.nextInt(100) >= hold) continue;
      invited.add(i);
    }

    final staged = pickStaged(invited, gauges, random);
    final after = [
      for (var i = 0; i < gauges.length; i++)
        i == staged
            ? (
                pressure: (gauges[i].pressure + heatPerBeat).clamp(0, pressureCap),
                cooldown: cooldownAfterStaging(random),
              )
            : (pressure: gauges[i].pressure, cooldown: gauges[i].cooldown > 0 ? gauges[i].cooldown - 1 : 0),
    ];
    return (staged: staged, after: after);
  }

  static int? pickStaged(List<int> invited, List<BogeyGauge> gauges, Random random) {
    var best = -1;
    var ties = 0;
    for (final i in invited) {
      final p = gauges[i].pressure;
      if (best < 0 || p > gauges[best].pressure) {
        best = i;
        ties = 1;
      } else if (p == gauges[best].pressure) {
        ties++;
        if (random.nextInt(ties) == 0) best = i;
      }
    }
    return best < 0 ? null : best;
  }

  static List<GrowthRingData> rollable(List<GrowthRingData> activeRings) =>
      activeRings.where((r) => r.category == BoonsBogies.kCategoryBogey && !r.retired).toList(growable: false);

  static int advanceForOutcome(int advanceCount, {required BogeyOutcome outcome, int holdSteps = 1}) =>
      outcome == BogeyOutcome.faltered
      ? BoonsBogies.nextBogeyAdvance(advanceCount)
      : BoonsBogies.fadedBogeyAdvance(advanceCount, steps: holdSteps);

  static int pressureForOutcome(int pressure, BogeyOutcome outcome) => outcome == BogeyOutcome.held ? 0 : pressure;

  static String injectionText(GrowthRingData ring, String charName, {String? hook, String? boon}) {
    final situation = (hook ?? '').trim();
    final tool = (boon ?? '').trim();
    final flaw = ring.content.trim();
    return situation.isEmpty
        ? 'This reply, the moment reaches $charName: $flaw. '
              '$charName may falter or may meet it — play it small and inside '
              'the scene.'
        : 'This reply, $situation puts $flaw directly in front of $charName. '
              '$charName may falter or may meet it — play it small and inside '
              'the scene.'
              '${tool.isEmpty ? '' : ' If $charName holds, let $tool be what '
                        'holds steady.'}';
  }
}
