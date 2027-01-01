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
import 'doors/turn/pov_pass.dart';

import 'package:front_porch_ai/database/database.dart';

import 'growth_bb_expiry.dart';
import 'growth_boons_bogies.dart';
import 'growth_milestones.dart';
import 'growth_ops.dart';
import 'growth_physics.dart';
import 'growth_store.dart';

bool boonsBogiesOff() => false;

bool bbEnabledAlways(String id) => true;

class GrowthProposedOp {
  final GrowthOpAction action;

  final String? ringId;

  final String? oldContent;

  final String text;
  final String category;
  final List<int> sourcePositions;

  final double seedStrength;

  final String? linkedBoonId;

  bool accepted = true;

  GrowthProposedOp({
    required this.action,
    this.ringId,
    this.oldContent,
    this.text = '',
    this.category = 'trait',
    this.sourcePositions = const [],
    this.seedStrength = GrowthPhysics.kNewRingStrength,
    this.linkedBoonId,
  });
}

class GrowthOwnerProposals {
  final PovPass? pass;
  final String ownerId;
  final String ownerName;
  final List<GrowthProposedOp> ops;

  final bool distilled;

  final bool boonsBogies;

  GrowthOwnerProposals({this.pass, required this.ownerId, required this.ownerName, required this.ops, this.distilled = false, this.boonsBogies = true});
}

class GrowthReviewBatch {
  final String sessionId;

  final int cursorTarget;
  final List<GrowthOwnerProposals> owners;

  GrowthReviewBatch({required this.sessionId, required this.cursorTarget, required this.owners});

  int get totalProposals => owners.fold(0, (n, o) => n + o.ops.length);
}

class GrowthReview {
  final GrowthStore store;
  final String? Function() getSessionId;
  final bool Function() getIsGroup;

  final bool Function() getBoonsBogiesEnabled;

  final Future<void> Function() onApplied;
  final VoidCallback onNotify;

  final GrowthMilestones? Function() getMilestones;

  GrowthReview({
    required this.store,
    required this.getSessionId,
    required this.getIsGroup,
    this.getBoonsBogiesEnabled = boonsBogiesOff,
    this.getMilestones = _noMilestones,
    required this.onApplied,
    required this.onNotify,
  });

  static GrowthMilestones? _noMilestones() => null;

  GrowthReviewBatch? _pending;
  GrowthReviewBatch? get pending => _pending;

  bool hasPendingFor(String? sessionId) => _pending != null && sessionId != null && _pending!.sessionId == sessionId;

  void park(GrowthReviewBatch batch) {
    _pending = batch;
    onNotify();
  }

  Future<({int added, int reinforced, int revised, int retired})> applyOwnerProposals(String sessionId, GrowthOwnerProposals owner) async {
    final rings = await store.ringsFor(sessionId, owner.ownerId);
    final byId = {for (final r in rings) r.id: r};
    final addCap = owner.distilled ? kDistillApplyCap : GrowthPhysics.kMaxNewRingsPerPass;
    final boonsBogiesOn = getBoonsBogiesEnabled() && owner.boonsBogies;
    final advancedThisPass = <String>{};
    var activeBogeys = rings.where((r) => !r.retired && BoonsBogies.isBogey(r)).length;
    var adds = 0;
    var reinforced = 0;
    var revised = 0;
    var retired = 0;
    for (final op in owner.ops) {
      if (owner.pass?.valid == false) break;
      if (!op.accepted) continue;
      switch (op.action) {
        case GrowthOpAction.add:
          if (adds >= addCap) {
            debugPrint('[Growth] add cap ($addCap) reached — dropping: ${op.text}');
            continue;
          }
          if (op.category == BoonsBogies.kCategoryBogey && activeBogeys >= BoonsBogies.kMaxActiveBogies) {
            debugPrint(
              '[Growth] bogey cap (${BoonsBogies.kMaxActiveBogies}) reached '
              '— dropping: ${op.text}',
            );
            continue;
          }
          final bogey = op.category == BoonsBogies.kCategoryBogey;
          if (bogey && !boonsBogiesOn) continue;
          final milestones = getMilestones();
          final asks = milestones != null && (bogey || (op.category == 'skill' && boonsBogiesOn));
          if (asks && _alreadyOnCard(rings, op.text)) {
            debugPrint('[Growth] already on the card — dropping: ${op.text}');
            continue;
          }
          adds++;
          if (bogey) activeBogeys++;
          if (asks) {
            await milestones.proposeAdd(
              sessionId: sessionId,
              characterId: owner.ownerId,
              text: op.text,
              bogey: bogey,
              sourcePositions: op.sourcePositions,
              linkedBoon: op.linkedBoonId,
              povSources: owner.pass?.view.sources(op.sourcePositions),
            );
            break;
          }
          final base = switch (op.category) {
            'skill' when boonsBogiesOn => BoonsBogies.boonMetadata(),
            BoonsBogies.kCategoryBogey => BoonsBogies.bogeyMetadata(linkedBoon: op.linkedBoonId),
            _ => null,
          };
          await store.addRing(
            sessionId: sessionId,
            characterId: owner.ownerId,
            content: op.text,
            category: op.category,
            sourcePositions: op.sourcePositions,
            strength: op.seedStrength,
            metadata: owner.pass?.metadata(base, op.sourcePositions) ?? base,
          );
          break;
        case GrowthOpAction.reinforce:
          final ring = byId[op.ringId];
          if (ring == null || ring.retired) continue;
          final positions = GrowthStore.mergedReceipts(ring, op.sourcePositions);
          String withUndo() {
            final base = BoonsBogies.metadataWithUndo(ring, at: op.sourcePositions.isEmpty ? 0 : op.sourcePositions.last);
            return owner.pass?.metadata(base, positions) ?? base;
          }
          if (BoonsBogies.isBoon(ring)) {
            if (advancedThisPass.contains(ring.id)) continue;
            await getMilestones()?.proposeMasterIfCrossing(ring, strengthAfter: GrowthPhysics.reinforced(ring.strength));
            await store.reinforceBoon(
              ring,
              advanceCount: BoonsBogies.nextBoonAdvance(ring.advanceCount),
              metadata: withUndo(),
              sourcePositions: op.sourcePositions,
            );
            advancedThisPass.add(ring.id);
          } else if (BoonsBogies.isBogey(ring)) {
            if (advancedThisPass.contains(ring.id)) continue;
            await store.reinforceBogey(
              ring,
              advanceCount: BoonsBogies.nextBogeyAdvance(ring.advanceCount),
              metadata: withUndo(),
              sourcePositions: op.sourcePositions,
            );
            advancedThisPass.add(ring.id);
          } else {
            await store.reinforceRing(ring, sourcePositions: op.sourcePositions,
                metadata: owner.pass?.metadata(ring.metadata, positions));
          }
          reinforced++;
          break;
        case GrowthOpAction.revise:
          final ring = byId[op.ringId];
          if (ring == null) continue;
          final base = BoonsBogies.isBoonOrBogey(ring) ? BoonsBogies.metadataWithUndo(ring) : null;
          final pass = owner.pass;
          final positions = pass?.revisionPositions(ring.sourceMessageIds);
          await store.reviseRing(ring, content: op.text, positions: positions,
              metadata: pass?.metadata(base ?? ring.metadata, positions!) ?? base);
          revised++;
          break;
        case GrowthOpAction.retire:
          if (op.ringId == null) continue;
          final ring = byId[op.ringId];
          if (ring == null) continue;
          if (BoonsBogies.isBogey(ring)) {
            await getMilestones()?.proposeOvercome(ring);
            continue;
          }
          if (BoonsBogies.isBoon(ring)) {
            final milestones = getMilestones();
            if (milestones != null) {
              await GrowthBbExpiry.offer(milestones, ring, reason: GrowthBbExpiry.request);
              continue;
            }
          }
          await store.retireRing(op.ringId!);
          retired++;
          break;
      }
    }
    if (owner.distilled && adds > 0) {
      await store.archiveLegacyBlob(sessionId, owner.ownerId, isGroup: getIsGroup());
    }
    return (added: adds, reinforced: reinforced, revised: revised, retired: retired);
  }

  Future<bool> undoBoonBogey(String sessionId, String characterId, String ringId) async {
    final rings = await store.ringsFor(sessionId, characterId);
    GrowthRingData? target;
    for (final ring in rings) {
      if (ring.id == ringId) {
        target = ring;
        break;
      }
    }
    if (target == null) return false;
    final undo = BoonsBogies.undoOf(target);
    if (undo == null) return false;
    await store.restoreUndo(target, undo);
    await onApplied();
    onNotify();
    debugPrint('[Growth] ↶ Undo applied to ${target.content}');
    return true;
  }

  Future<void> apply() async {
    final batch = _pending;
    if (batch == null) return;
    if (getSessionId() != batch.sessionId) {
      _pending = null;
      onNotify();
      return;
    }
    if (batch.owners.any((o) => o.pass?.valid == false)) {
      _pending = null;
      onNotify();
      return;
    }
    for (final owner in batch.owners) {
      await applyOwnerProposals(batch.sessionId, owner);
      owner.pass?.finish();
    }
    await store.setCursor(batch.sessionId, batch.cursorTarget);
    _pending = null;
    await onApplied();
    onNotify();
    debugPrint('[Growth] ✓ Review applied (${batch.totalProposals} proposal(s))');
  }

  Future<void> discard() async {
    final batch = _pending;
    _pending = null;
    if (batch == null) return;
    if (getSessionId() == batch.sessionId) {
      await store.setCursor(batch.sessionId, batch.cursorTarget);
    }
    onNotify();
    debugPrint('[Growth] ✗ Review discarded');
  }

  void abandon() {
    if (_pending == null) return;
    _pending = null;
    onNotify();
  }
}

const int kDistillApplyCap = 8;

bool _alreadyOnCard(List<GrowthRingData> rings, String text) {
  String norm(String s) => s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r'[.!]+$'), '');
  final want = norm(text);
  return rings.any((r) => !r.retired && norm(r.content) == want);
}
