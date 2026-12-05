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

import 'package:front_porch_ai/database/database.dart' show GrowthRingData;

import '../growth_bb_expiry.dart';
import '../growth_boons_bogies.dart';
import '../growth_link_overcome.dart';
import '../growth_milestones.dart';
import '../growth_ops.dart';
import '../growth_review.dart';
import '../growth_store.dart';

/// One owner's ring physics for one Growth pass, applied at pass time in
/// both modes (the JournalStore.coolCards precedent — a later discarded
/// review does not undo physics).
///
/// - Rings the pass actively engaged ([ops] reinforcing or revising them)
///   do not fade; nor do [held] ones (a too-soon reinforce the interval
///   refused, or an opted-out owner's frozen boons and bogies).
/// - Every other non-established ordinary ring steps down.
/// - Bogeys never fade on silence ("not offered" holds — §3 absence
///   amendment). Only the [copes] the pass cited wear one down a step
///   (two while the linked boon is Master — phase 7).
/// - A Master-linked flaw the cope wore to nothing has its Overcome offered
///   through [milestones] (`LinkedOvercome`), citing the cope's messages.
///
/// [copes] maps each coped ring id to its in-window messages. The caller
/// skips this on a rewound re-check, which has no new messages.
Future<void> applyGrowthPassPhysics(
  GrowthStore store,
  String sessionId,
  String ownerId, {
  required List<GrowthProposedOp> ops,
  required Set<String> held,
  required Map<String, List<int>> copes,
  GrowthMilestones? milestones,
}) async {
  final engaged = <String>{
    for (final op in ops)
      if (op.action == GrowthOpAction.reinforce ||
          op.action == GrowthOpAction.revise)
        ?op.ringId,
    ...held,
  };
  // A fade card the user has not answered yet holds the ring. Another
  // pass must not wear it down or retire it under the open ask.
  final pendingFade = await _pendingFadeIds(milestones, sessionId, ownerId);
  engaged.addAll(pendingFade);
  final heldBoons = await store.fadeUnreinforced(sessionId, ownerId, engaged);
  final fresh = await _copesNotYetWorn(store, sessionId, ownerId, copes);
  fresh.removeWhere((id, _) => pendingFade.contains(id));
  final cope = await store.bogeys.cope(sessionId, ownerId, fresh.keys.toSet());
  for (final entry in fresh.entries) {
    var after = 0;
    for (final step in cope.steps) {
      if (step.ring.id == entry.key) after = step.after;
    }
    await store.bogeys.noteCoped(entry.key, entry.value, advance: after);
  }
  if (milestones == null) return;
  for (final ring in heldBoons) {
    await GrowthBbExpiry.offer(milestones, ring, reason: GrowthBbExpiry.wear);
  }
  if (cope.linked.isNotEmpty) {
    await LinkedOvercome.offer(milestones, cope.linked, fresh);
  }
  final linkedIds = {for (final step in cope.linked) step.ring.id};
  for (final step in cope.toZero) {
    if (linkedIds.contains(step.ring.id)) continue;
    await store.bogeys.setArc(step.ring, falterRun: 0, quiet: true);
    final current = await _ring(store, sessionId, ownerId, step.ring.id);
    await GrowthBbExpiry.offer(
      milestones,
      current ?? step.ring,
      reason: GrowthBbExpiry.wear,
    );
  }
}

/// Ring ids with a fade card still waiting on the user.
Future<Set<String>> _pendingFadeIds(
  GrowthMilestones? milestones,
  String sessionId,
  String ownerId,
) async {
  if (milestones == null) return const {};
  final ids = <String>{};
  for (final moment in await milestones.momentsFor(
    sessionId,
    characterId: ownerId,
  )) {
    if (moment.status != 'pending' || moment.ringId == null) continue;
    if (moment.kind != MilestoneKind.boonFaded.wire &&
        moment.kind != MilestoneKind.bogeyFaded.wire) {
      continue;
    }
    ids.add(moment.ringId!);
  }
  return ids;
}

/// Drop copes whose positions the beat (or an earlier pass) already wore
/// at this fire count, so one reply cannot step a flaw twice.
Future<Map<String, List<int>>> _copesNotYetWorn(
  GrowthStore store,
  String sessionId,
  String ownerId,
  Map<String, List<int>> copes,
) async {
  final byId = {
    for (final ring in await store.ringsFor(sessionId, ownerId)) ring.id: ring,
  };
  final fresh = <String, List<int>>{};
  for (final entry in copes.entries) {
    final ring = byId[entry.key];
    if (ring != null && BoonsBogies.alreadyCoped(ring, entry.value)) continue;
    fresh[entry.key] = entry.value;
  }
  return fresh;
}

Future<GrowthRingData?> _ring(
  GrowthStore store,
  String sessionId,
  String ownerId,
  String id,
) async {
  for (final ring in await store.ringsFor(sessionId, ownerId)) {
    if (ring.id == id) return ring;
  }
  return null;
}
