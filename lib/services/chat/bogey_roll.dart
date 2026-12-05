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

/// One bogey's gauge: heat 0..100 and replies of rest left.
typedef BogeyGauge = ({int pressure, int cooldown});

/// One reply's staging: the flaw that reached the reply (null = the story
/// invited none), and every gauge after the reply, index for index.
typedef BogeyStaging = ({int? staged, List<BogeyGauge> after});

/// How a staged beat landed, read off the reply that was actually written.
enum BogeyOutcome {
  /// The flaw showed and cost something: the tally climbs one step.
  faltered,

  /// The moment came and it was met: the tally wears down.
  held,
}

/// Bogey staging — the plot-driven half of Boons & Bogies
/// (docs/design/boons-and-bogies.md §6, maintainer ruling 2026-11-28).
///
/// The story decides WHEN a flaw surfaces. [BogeyBeat][hook] names the flaw
/// the situation in this message invites — a ninja sneaking into a fortress
/// invites "loud footsteps" — and a flaw whose situation never arrives stays
/// quiet. Nothing accrues per reply, so a flaw can no longer be crowned
/// Master by the calendar.
///
/// The reply decides WHETHER it cost anything. [BogeyOutcome] is read off the
/// text that was written after the beat was staged, and it is the only thing
/// that moves the ladder ([advanceForOutcome]). Staging on its own moves
/// nothing: a relevant scene entrenches a flaw only if the character
/// actually fell for it.
///
/// Two guardrails stay mechanical. A linked boon keeps an invited flaw out of
/// the reply altogether (`BoonLink.chancePercentOf`, ruling 20), and a flaw
/// worn to nothing is staged only where the scene has real stakes
/// ([mayStageWorn]), so an arc winds down without the feature deleting the
/// flaw mid-story.
///
/// Pure and side-effect free, like `PressureRoll`: the caller owns the stored
/// gauges and commits a staged beat itself.
class BogeyRoll {
  BogeyRoll._();

  /// Replies of rest a staged beat starts, [cooldownMin]..[cooldownMax]. A
  /// scene that keeps offering one flaw punctuates instead of narrating
  /// every reply.
  static const int cooldownMin = 2;
  static const int cooldownMax = 4;

  /// Heat one staged beat adds, capped at [pressureCap]. Heat is the meter
  /// the sidebar shows: how hard this flaw still owns them. A beat they meet
  /// clears it ([pressureForOutcome]), so the bar falls as the arc turns.
  static const int heatPerBeat = 25;

  static const int pressureCap = 100;

  /// Faltered beats in a row a flaw needs before Master can be offered at
  /// all. Under the timer the twelfth fire asked on its own, and twelve
  /// replies' worth of dice was evidence enough. Now that the story decides
  /// when a flaw shows, a count can reach twelve while every one of those
  /// moments was met cheaply, so the ask also wants a streak of actually
  /// falling for it. `BoonsBogies.falterRunOf` carries the streak.
  static const int kMasterFalterRun = 3;

  /// Replies of rest a staged beat starts.
  static int cooldownAfterStaging(Random random) =>
      PressureRoll.cooldownAfterFire(
        min: cooldownMin,
        max: cooldownMax,
        random: random,
      );

  /// Whether a flaw may be staged this reply. A flaw whose arc has turned —
  /// one a cope has worn to nothing, `BoonsBogies.isQuietOf` — waits for a
  /// scene with real stakes ([highStakes], the emotional judge's own read of
  /// this message), so an arc quiets down while the flaw stays active and a
  /// last test can still find it. A flaw that has never been worn shows the
  /// moment the story invites it: a new addition must not be held hostage to
  /// a scene the judge happens to call heavy.
  static bool mayStageWorn({required bool quiet, required bool highStakes}) =>
      !quiet || highStakes;

  /// One reply over [gauges].
  ///
  /// [hooked] is index-for-index whether the story invited that flaw in this
  /// message. [stageable] is index-for-index whether it may be staged at all
  /// ([mayStageWorn]). [chancePercents] is each flaw's linked-boon hold
  /// (`BoonLink.chancePercentFor`); 100 means nothing holds it back.
  ///
  /// Draws once per invited flaw whose boon actually holds (so an unlinked
  /// chat consumes no extra draws), then once for the cooldown it starts.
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
                pressure: (gauges[i].pressure + heatPerBeat).clamp(
                  0,
                  pressureCap,
                ),
                cooldown: cooldownAfterStaging(random),
              )
            : (
                pressure: gauges[i].pressure,
                cooldown: gauges[i].cooldown > 0
                    ? gauges[i].cooldown - 1
                    : 0,
              ),
    ];
    return (staged: staged, after: after);
  }

  /// The beat among [invited]: the flaw with the most heat behind it. Ties
  /// break by reservoir pick, so a fair coin decides and no list is kept.
  static int? pickStaged(
    List<int> invited,
    List<BogeyGauge> gauges,
    Random random,
  ) {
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

  /// The flaws one reply stages for: active flaws of one owner. Pinned flaws
  /// still surface — a pin protects a flaw from fading, not from the story.
  static List<GrowthRingData> rollable(List<GrowthRingData> activeRings) =>
      activeRings
          .where((r) => r.category == BoonsBogies.kCategoryBogey && !r.retired)
          .toList(growable: false);

  /// The tally one verdict leaves. A falter steps the flaw up one rung
  /// (`BoonsBogies.nextBogeyAdvance`, which holds one below Master), and a
  /// beat they meet wears it down by [holdSteps] (`BoonLink.copeStepsFor`:
  /// two while its linked boon is Master). Staging never calls this.
  static int advanceForOutcome(
    int advanceCount, {
    required BogeyOutcome outcome,
    int holdSteps = 1,
  }) => outcome == BogeyOutcome.faltered
      ? BoonsBogies.nextBogeyAdvance(advanceCount)
      : BoonsBogies.fadedBogeyAdvance(advanceCount, steps: holdSteps);

  /// The heat one verdict leaves: a met beat clears the meter, because the
  /// thing the bar measures is the flaw still holding them.
  ///
  /// A falter leaves the heat the beat already added; the meter only ever
  /// falls when the flaw is met.
  static int pressureForOutcome(int pressure, BogeyOutcome outcome) =>
      outcome == BogeyOutcome.held ? 0 : pressure;

  /// The beat injected when a flaw surfaces (§6). It names the flaw, the
  /// situation in the user's own message that invited it, and leaves the
  /// outcome open, because a reply told only to *show* a flaw can never
  /// watch it be overcome. Regen and swipe re-inject this identical line and
  /// the user's own regen reason is the only thing steering how it lands
  /// (ruling 19), so the hook cannot become a reroll lever.
  static String injectionText(
    GrowthRingData ring,
    String charName, {
    String? hook,
    String? boon,
  }) {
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
