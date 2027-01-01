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

class BogeyRolls {
  BogeyRolls(this._d, {Random? random}) : _random = random ?? Random();

  final ControlsDeps _d;
  final Random _random;

  RealismGraph get _g => _d.graph();

  bool Function()? judgeRuns;

  String _sceneRead = '';

  void noteSceneRead(String intensity) =>
      _sceneRead = intensity.trim().toLowerCase();

  bool Function(String)? bbEnabledFor;

  bool Function()? globalEnabled;

  bool mayRollFor(String ownerId) {
    if (!(globalEnabled?.call() ?? false)) return false;
    if (!(bbEnabledFor?.call(ownerId) ?? true)) return false;
    if (!(judgeRuns?.call() ?? false)) return false;
    return _sceneRead.isNotEmpty;
  }

  String? _owedFor;

  void oweRoll(String? ownerId) {
    _owedFor = (ownerId == null || ownerId.isEmpty) ? null : ownerId;
    _sceneRead = ''; // this message has not been read yet
  }

  Future<GrowthRingData?> settleOwed(String speakerId) async {
    final owner = _owedFor;
    if (owner == null || owner != speakerId) return null;
    _owedFor = null;
    return rollTurn(owner);
  }

  bool get _highStakes => _sceneRead == 'strong';

  Future<GrowthRingData?> rollTurn(String ownerId) async {
    final session = _d.session.currentSessionId;
    if (session == null) return null;
    final all = _g.growthStore.activeRingsFor(session, ownerId);
    if (!all.any(BoonsBogies.isBogey)) return null;
    final member = _d.session.groupCharacters
        .where((c) => _d.session.characterIdFor(c) == ownerId)
        .firstOrNull;
    final view = member == null ? null : _g.memorySpeakerHistory(member);
    final owned = all
        .where(
          (r) =>
              view == null ||
              view.citationsVisible(r.sourceMessageIds, r.metadata),
        )
        .toList();
    final rings = BogeyRoll.rollable(owned);
    final bogeys = _g.growthStore.bogeys;
    final name = _nameFor(ownerId);
    final GrowthRingData? tested = rings.cast<GrowthRingData?>().firstWhere(
      (r) => r!.bogeyPending != null && r.bogeyDelivered,
      orElse: () => null,
    );
    for (final r in rings) {
      if (r.bogeyPending != null) await bogeys.clearDelivered(r);
    }
    if (rings.isEmpty || !mayRollFor(ownerId)) return null;

    final messages = _g.evals.getMessages();
    final prior = tested == null
        ? null
        : messages.reversed
              .where((m) => BoonsBogies.ownerReply(m, ownerId, name))
              .firstOrNull;
    // The judge sees a speaker-filtered view. Growth receipts index the
    // complete transcript, and the newest row is normally the user's.
    final at = prior == null
        ? -1
        : _d.session.messages.lastIndexWhere((m) => identical(m, prior));
    final priorMisses = [for (final r in rings) BoonsBogies.missesOf(r)];
    final chances = [for (final r in rings) BoonLink.chancePercentOf(r, owned)];
    final stageable = [
      for (final r in rings)
        BogeyRoll.mayStageWorn(
          quiet: BoonsBogies.isQuietOf(r),
          highStakes: _highStakes,
        ),
    ];
    // A resting flaw must not win the only nomination over a live one.
    final candidates = [
      for (var i = 0; i < rings.length; i++)
        if (stageable[i] && rings[i].bogeyCooldown == 0 && chances[i] > 0) i,
    ];
    final checkContext = candidates.any(
      (i) => priorMisses[i] >= BogeyRoll.dueAfter(chances[i]) - 1,
    );
    final raw = candidates.isEmpty && at < 0
        ? null
        : await _g.transport.structured(kBogeyBeatToolName, 'bogey_beat')(
            debugLabel: 'bogey_beat',
            tools: kBogeyBeatEvalTools,
            buildPrompt: ({required bool toolsMode}) => BogeyBeat.prompt(
              charName: name,
              flaws: [for (final i in candidates) rings[i].content],
              recent: recentExchange(
                messages,
                take: BogeyBeat.kWindow * (checkContext ? 2 : 1),
              ),
              checkContext: checkContext,
              stagedFlaw: at < 0 ? null : tested?.content,
              priorReply: prior == null
                  ? null
                  : clampEvalMessage(prior.promptText),
              toolsMode: toolsMode,
            ),
          );
    final text = raw ?? '';

    final outcome = raw == null ? null : BogeyBeat.parseOutcome(text);
    if (_d.session.currentSessionId != session || !mayRollFor(ownerId)) {
      return null;
    }
    if (outcome != null && tested != null && at >= 0) {
      if (outcome == BogeyOutcome.held) {
        final already = BoonsBogies.alreadyCoped(tested, [at]);
        if (!already) {
          final cope = await bogeys.cope(session, ownerId, {tested.id});
          final after = _after(cope, tested.id, tested.advanceCount);
          await bogeys.noteCoped(tested.id, [at], advance: after);
          await bogeys.setArc(tested, falterRun: 0, quiet: after == 0);
          final milestones = _g.growthMilestones;
          if (cope.linked.isNotEmpty) {
            await LinkedOvercome.offer(milestones, cope.linked, {
              tested.id: [at],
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
        await bogeys.setArc(tested, falterRun: run, quiet: false);
      }
    }

    final hook = raw == null ? null : BogeyBeat.parseHook(text);
    final situation = BogeyBeat.parseSituation(text);
    final invited =
        hook == null || hook > candidates.length || situation.isEmpty
        ? -1
        : candidates[hook - 1];
    final staging = BogeyRoll.stage(
      gauges: [
        for (final r in rings)
          (pressure: r.bogeyPressure, cooldown: r.bogeyCooldown),
      ],
      hooked: [for (var i = 0; i < rings.length; i++) i == invited],
      stageable: stageable,
      chancePercents: chances,
      misses: priorMisses,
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
      await bogeys.fire(
        staged,
        text: BogeyRoll.injectionText(
          staged,
          name,
          hook: situation,
          boon: boon?.content,
        ),
        cooldown: staging.after[index].cooldown,
        advance: staged.advanceCount,
      );
      await bogeys.recordGauge(
        staged,
        pressure: staging.after[index].pressure,
        cooldown: staging.after[index].cooldown,
      );
    }
    for (var i = 0; i < rings.length; i++) {
      if (staging.misses[i] == priorMisses[i]) continue;
      await bogeys.setMisses(rings[i], staging.misses[i]);
    }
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
