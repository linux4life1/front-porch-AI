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
import 'package:front_porch_ai/services/chat/bogey_roll.dart';
import 'package:front_porch_ai/services/chat/doors/controls/controls_deps.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/growth_bb_expiry.dart';
import 'package:front_porch_ai/services/chat/growth_bogey_beat.dart';
import 'package:front_porch_ai/services/chat/growth_bb_link.dart';
import 'package:front_porch_ai/services/chat/growth_boons_bogies.dart';
import 'package:front_porch_ai/services/chat/growth_link_overcome.dart';
import 'package:front_porch_ai/services/chat/growth_store/growth_bogey_store.dart';
import 'package:front_porch_ai/services/chat/llm_eval_engine/eval_window.dart';
import 'package:front_porch_ai/services/chat/realism_tools.dart';

/// The turn-side half of bogeys (docs/design/boons-and-bogies.md §6): the
/// gates, the beat judge that reads the story, the parked line regen/swipe
/// re-inject, and the verdict that moves the tally.
///
/// The math is [BogeyRoll] (pure) and the judge's wire format is [BogeyBeat]
/// (pure); this class owns the gates, the one model call and the store
/// writes. Chance Time's own gate and parking stay in [ChanceTime] — the two
/// never share a pending slot.
///
/// The judge rides the text transport. It has no native tool arm yet, so a
/// tool-preferring backend gets prose it must still be readable from and
/// [BogeyBeat]'s parsers are what decide; folding `report_bogey_beat` into
/// the prefix-sharing judge list is the follow-up that would also drop this
/// call's cost to zero.
class BogeyRolls {
  BogeyRolls(this._d, {Random? random}) : _random = random ?? Random();

  final ControlsDeps _d;
  final Random _random;

  RealismGraph get _g => _d.graph();

  /// The emotional judge runs this turn (Realism on). False = unknown scene,
  /// gate closed (spec §6: no roll on a scene the judge did not read).
  bool Function()? judgeRuns;

  /// The emotional judge's own intensity for this user turn's message, as
  /// it answered — before mood physics holds or eases it. Cleared when the
  /// turn owes its roll ([oweRoll]), written by the judge, read by the gate.
  String _sceneRead = '';

  /// The judge path's hook (wired through [RealismEvals.noteSceneRead]).
  void noteSceneRead(String intensity) =>
      _sceneRead = intensity.trim().toLowerCase();

  /// Ruling 18: the owner's participation switch, wired by the door.
  bool Function(String)? bbEnabledFor;

  /// The Porch Life chain (Growth Rings → Boons & Bogies → Bogey rolls).
  bool Function()? globalEnabled;

  /// The gate: may a flaw be staged at all for [ownerId] right now?
  ///
  /// - Any switch in the Porch Life chain off, or this member's: no.
  /// - Realism off, or no intensity read for THIS message (a judge that
  ///   failed, a lite speaker): closed — the story was never read, so
  ///   nothing is known about what it invites.
  ///
  /// A parked line is no reason to close it: [rollTurn] releases the previous
  /// reply's beat itself, after reading how it landed.
  ///
  /// A strong read no longer holds a flaw back. Under the timer it was a
  /// courtesy; a heavy scene is now exactly where a flaw belongs, and the
  /// read still decides one thing — whether a flaw worn to nothing may
  /// surface again ([BogeyRoll.mayStageWorn]).
  bool mayRollFor(String ownerId) {
    if (!(globalEnabled?.call() ?? false)) return false;
    if (!(bbEnabledFor?.call(ownerId) ?? true)) return false;
    if (!(judgeRuns?.call() ?? false)) return false;
    return _sceneRead.isNotEmpty;
  }

  /// The owner a fresh user turn owes its one roll to (§6), or null. The
  /// send path sets it before the emotional judge runs; [settleOwed] rolls
  /// it after, so the scene gate reads THIS message's verdict instead of
  /// the previous one's. Regen, swipe and Continue never owe a roll.
  String? _owedFor;

  /// The send path's verdict for this user turn: [ownerId] is owed a roll,
  /// or null when nobody is (Chance Time fired, a guest was addressed).
  /// Always called, so a roll a cancelled turn never settled cannot leak
  /// into the next one.
  void oweRoll(String? ownerId) {
    _owedFor = (ownerId == null || ownerId.isEmpty) ? null : ownerId;
    _sceneRead = ''; // this message has not been read yet
  }

  /// The turn engine, after the speaker's judges and before the prompt is
  /// built: roll once if [speakerId] is the owner this turn owes. A reply
  /// by anyone else (a guest first) leaves the roll owed to a later reply
  /// of the same turn.
  Future<GrowthRingData?> settleOwed(String speakerId) async {
    final owner = _owedFor;
    if (owner == null || owner != speakerId) return null;
    _owedFor = null;
    return rollTurn(owner);
  }

  /// Whether this message reads as a scene with real stakes. The emotional
  /// judge's raw answer for THIS message, never the mood it settled into.
  bool get _highStakes => _sceneRead == 'strong';

  /// One reply for [ownerId]: settle the beat the last reply was asked to
  /// carry, then stage at most one flaw the story just invited. Returns the
  /// staged ring (null = the story offered nothing this turn).
  ///
  /// One model call does both halves, and it is the only cost plot-driven
  /// staging adds. Order matters: the verdict is written before the new
  /// beat, so a flaw that just fell for itself cannot be staged twice on the
  /// strength of the reply that proved it.
  Future<GrowthRingData?> rollTurn(String ownerId) async {
    final session = _d.session.currentSessionId;
    if (session == null) return null;
    final owned = _g.growthStore.activeRingsFor(session, ownerId);
    final rings = BogeyRoll.rollable(owned);
    final bogeys = _g.growthStore.bogeys;
    final name = _nameFor(ownerId);
    // The flaw the previous reply was told to carry. mayRollFor guarantees at
    // most one is parked, and a delivered one is the only beat with an
    // outcome to read. Captured before the release below empties the slot.
    final GrowthRingData? tested = rings.cast<GrowthRingData?>().firstWhere(
      (r) => r!.bogeyPending != null && r.bogeyDelivered,
      orElse: () => null,
    );
    // Release every parked line now that its reply is written. This used to
    // happen at the start of the user turn, which wiped the beat before the
    // judge could read how it landed; the next prompt must not re-inject a
    // moment that has passed either.
    for (final r in rings) {
      if (r.bogeyPending != null) await bogeys.clearDelivered(r);
    }
    if (rings.isEmpty || !mayRollFor(ownerId)) return null;

    // The shared tools door: native call first, text floor after, one probe
    // per backend per run — the same transport every other structured eval
    // rides, so a tool-preferring backend is never asked twice in prose.
    final raw = await _g.transport.structured(kBogeyBeatToolName, 'bogey_beat')(
      debugLabel: 'bogey_beat',
      tools: kBogeyBeatEvalTools,
      buildPrompt: ({required bool toolsMode}) => BogeyBeat.prompt(
        charName: name,
        flaws: [for (final r in rings) r.content],
        recent: recentExchange(_g.evals.getMessages(), take: BogeyBeat.kWindow),
        stagedFlaw: tested?.content,
        toolsMode: toolsMode,
      ),
    );
    final text = raw ?? '';

    // The verdict moves the tally. An answer the judge did not give holds it
    // exactly: an unknown outcome never wears a flaw down or crowns it.
    final outcome = raw == null ? null : BogeyBeat.parseOutcome(text);
    if (outcome != null && tested != null) {
      if (outcome == BogeyOutcome.held) {
        final at = _g.evals.getMessages().length - 1;
        final already = at >= 0 && BoonsBogies.alreadyCoped(tested, [at]);
        // The growth pass may already have worn this reply. A second cope
        // would step a Master-linked flaw four times instead of two.
        if (!already) {
          final cope = await bogeys.cope(session, ownerId, {tested.id});
          final after = _after(cope, tested.id, tested.advanceCount);
          if (at >= 0) {
            await bogeys.noteCoped(tested.id, [at], advance: after);
          }
          await bogeys.setArc(tested, falterRun: 0, quiet: after == 0);
          final milestones = _g.growthMilestones;
          if (cope.linked.isNotEmpty) {
            await LinkedOvercome.offer(milestones, cope.linked, {
              tested.id: at >= 0 ? [at] : const <int>[],
            });
          }
          final linked = cope.linked.any((s) => s.ring.id == tested.id);
          if (!linked && cope.toZero.any((s) => s.ring.id == tested.id)) {
            await GrowthBbExpiry.offer(
              milestones,
              tested,
              reason: GrowthBbExpiry.wear,
            );
          }
        }
      } else {
        final run = BoonsBogies.falterRunOf(tested) + 1;
        // The rung that would cross Master asks first (ruling 8), and only
        // once the flaw has actually fallen for itself this many times in a
        // row. Twelve scattered stumbles across a long story is the plot
        // keeps visiting a flaw, not an arc that cost them anything.
        if (run >= BogeyRoll.kMasterFalterRun) {
          await _g.growthMilestones.proposeMasterIfCrossing(tested);
        }
        await bogeys.stumble(
          tested,
          advance: BogeyRoll.advanceForOutcome(
            tested.advanceCount,
            outcome: outcome,
          ),
        );
        // A falter takes the flaw off its quiet shelf: the story just proved
        // the thing still lands.
        await bogeys.setArc(tested, falterRun: run, quiet: false);
      }
    }

    // The invitation. An out-of-range number is a model that invented a
    // roster row: it stages nothing, same as "none".
    final hook = raw == null ? null : BogeyBeat.parseHook(text);
    final invited = (hook == null || hook > rings.length) ? -1 : hook - 1;
    final staging = BogeyRoll.stage(
      gauges: [
        for (final r in rings)
          (pressure: r.bogeyPressure, cooldown: r.bogeyCooldown),
      ],
      hooked: [for (var i = 0; i < rings.length; i++) i == invited],
      stageable: [
        for (final r in rings)
          BogeyRoll.mayStageWorn(
            quiet: BoonsBogies.isQuietOf(r),
            highStakes: _highStakes,
          ),
      ],
      chancePercents: [
        for (final r in rings) BoonLink.chancePercentOf(r, owned),
      ],
      random: _random,
    );

    final index = staging.staged;
    for (var i = 0; i < rings.length; i++) {
      if (i == index) continue;
      await bogeys.recordGauge(
        rings[i],
        pressure: staging.after[i].pressure,
        cooldown: staging.after[i].cooldown,
      );
    }
    GrowthRingData? staged;
    if (index != null) {
      staged = rings[index];
      final boon = BoonLink.linkedBoonOf(staged, owned);
      // Being asked to show a flaw is not evidence about it, so the tally
      // holds; only the next turn's verdict moves it.
      await bogeys.fire(
        staged,
        text: BogeyRoll.injectionText(
          staged,
          name,
          hook: BogeyBeat.parseSituation(text),
          boon: boon?.content,
        ),
        cooldown: staging.after[index].cooldown,
        advance: staged.advanceCount,
      );
      // fireBogey zeroes the gauge; the heat the beat earned goes back on it
      // so the meter shows what the story just put on them.
      await bogeys.recordGauge(
        staged,
        pressure: staging.after[index].pressure,
        cooldown: staging.after[index].cooldown,
      );
    }
    // The prompt reads rings from the desk's cache; a parked beat and the
    // new gauges must be visible to it before this reply is built.
    await _g.growthDesk.refreshCache();
    await _d.saveChat();
    return staged;
  }

  int _after(CopeResult cope, String id, int fallback) {
    for (final step in cope.steps) {
      if (step.ring.id == id) return step.after;
    }
    return fallback;
  }

  /// The owner's display name, for the nudge's sentence frame.
  String _nameFor(String id) {
    final active = _d.session.activeCharacter;
    if (active != null && _d.session.characterIdFor(active) == id) {
      return active.name;
    }
    for (final c in _d.session.groupCharacters) {
      if (_d.session.characterIdFor(c) == id) return c.name;
    }
    return 'the character';
  }
}
