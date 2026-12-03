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

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:uuid/uuid.dart';

import 'growth_boons_bogies.dart';
import 'growth_store.dart';
import 'milestone_proposal.dart';

export 'milestone_proposal.dart';

enum MilestoneKind {
  newBoon('new_boon'),
  newBogey('new_bogey'),
  masterBoon('master_boon'),
  masterBogey('master_bogey'),
  overcome('overcome'),

  boonFaded('boon_faded'),

  bogeyFaded('bogey_faded'),

  sceneLeft('scene_left');

  const MilestoneKind(this.wire);
  final String wire;

  static MilestoneKind? fromWire(String wire) {
    for (final k in values) {
      if (k.wire == wire) return k;
    }
    return null;
  }

  bool get isMaster => this == masterBoon || this == masterBogey;
}

enum MilestoneOutcome { done, bogeyCapFull, ringGone, alreadyDecided }

class GrowthMilestones {
  GrowthMilestones({required this.store, required this.getDb});

  final GrowthStore store;
  final AppDatabase? Function() getDb;

  Future<String?> propose({
    required String sessionId,
    required String characterId,
    required MilestoneKind kind,
    String? ringId,
    String? tier,
    MilestoneProposal? proposal,
  }) {
    final run = _proposals.then(
      (_) => _propose(
        sessionId: sessionId,
        characterId: characterId,
        kind: kind,
        ringId: ringId,
        tier: tier,
        proposal: proposal,
      ),
    );
    _proposals = run.then<void>(
      (_) {},
      onError: (Object e) {
        debugPrint('[Milestones] propose failed: $e');
      },
    );
    return run;
  }

  Future<void> _proposals = Future.value();

  Future<String?> _propose({
    required String sessionId,
    required String characterId,
    required MilestoneKind kind,
    String? ringId,
    String? tier,
    MilestoneProposal? proposal,
  }) async {
    final db = getDb();
    if (db == null) return null;
    for (final m in await _pending(db, sessionId, characterId)) {
      if (m.kind != kind.wire) continue;
      if (ringId != null && m.ringId == ringId) return m.id;
      if (ringId == null && proposal != null && MilestoneProposal.decode(m.payload)?.text == proposal.text) {
        return m.id;
      }
    }
    final id = const Uuid().v4();
    await db
        .into(db.growthMoments)
        .insert(
          GrowthMomentsCompanion.insert(
            id: id,
            sessionId: sessionId,
            characterId: characterId,
            kind: kind.wire,
            ringId: Value(ringId),
            tier: Value(tier),
            payload: Value(proposal?.encode()),
          ),
        );
    return id;
  }

  Future<void> proposeAdd({
    required String sessionId,
    required String characterId,
    required String text,
    required bool bogey,
    List<int> sourcePositions = const [],
    String? linkedBoon,
  }) => propose(
    sessionId: sessionId,
    characterId: characterId,
    kind: bogey ? MilestoneKind.newBogey : MilestoneKind.newBoon,
    tier: 'novice',
    proposal: MilestoneProposal(
      text: text,
      category: bogey ? BoonsBogies.kCategoryBogey : 'skill',
      sourcePositions: sourcePositions,
      linkedBoon: bogey ? linkedBoon : null,
    ),
  );

  Future<bool> proposeMasterIfCrossing(GrowthRingData ring, {double? strengthAfter}) async {
    if (!BoonsBogies.crossesMaster(ring, strengthAfter: strengthAfter)) {
      return false;
    }
    final id = await propose(
      sessionId: ring.sessionId,
      characterId: ring.characterId,
      kind: BoonsBogies.isBogey(ring) ? MilestoneKind.masterBogey : MilestoneKind.masterBoon,
      ringId: ring.id,
      tier: 'master',
    );
    return id != null;
  }

  Future<void> proposeOvercome(GrowthRingData ring) =>
      propose(sessionId: ring.sessionId, characterId: ring.characterId, kind: MilestoneKind.overcome, ringId: ring.id);

  Future<List<GrowthMomentData>> momentsFor(String sessionId, {String? characterId}) async {
    final db = getDb();
    if (db == null) return const [];
    final q = db.select(db.growthMoments)
      ..where(
        (m) => characterId == null
            ? m.sessionId.equals(sessionId)
            : m.sessionId.equals(sessionId) & m.characterId.equals(characterId),
      )
      ..orderBy([
        (m) => OrderingTerm.desc(m.createdAt),
        (m) => OrderingTerm.desc(const CustomExpression<int>('rowid')),
      ]);
    return q.get();
  }

  Future<GrowthMomentData?> nextToShow(String sessionId, {required int userMessages, required bool popupsOn}) async {
    if (!popupsOn) return null;
    final all = await momentsFor(sessionId);
    var lastShown = -1;
    for (final m in all) {
      final at = m.shownAt;
      if (at != null && at > lastShown) lastShown = at;
    }
    if (lastShown >= 0 && userMessages - lastShown < BoonsBogies.kMilestoneMinGapMessages) {
      return null;
    }
    final waiting = [
      for (final m in all)
        if (m.status == 'pending' && m.shownAt == null) m,
    ];
    return waiting.isEmpty ? null : waiting.last; // oldest: list is newest-first
  }

  Future<void> markShown(String id, int userMessages) =>
      _write(id, GrowthMomentsCompanion(shownAt: Value(userMessages), seen: const Value(true)));

  Future<void> markSeen(String id) => _write(id, const GrowthMomentsCompanion(seen: Value(true)));

  final Set<String> _deciding = {};

  Future<MilestoneOutcome> decide(String id, {required bool accept}) async {
    if (!_deciding.add(id)) return MilestoneOutcome.alreadyDecided;
    try {
      return await _decide(id, accept: accept);
    } finally {
      _deciding.remove(id);
    }
  }

  Future<MilestoneOutcome> _decide(String id, {required bool accept}) async {
    final db = getDb();
    if (db == null) return MilestoneOutcome.alreadyDecided;
    final m = await (db.select(db.growthMoments)..where((t) => t.id.equals(id))).getSingleOrNull();
    if (m == null || m.status != 'pending') {
      return MilestoneOutcome.alreadyDecided;
    }
    final kind = MilestoneKind.fromWire(m.kind);
    if (kind == null) {
      await _close(id, accepted: false);
      return MilestoneOutcome.ringGone;
    }
    final rings = await store.ringsFor(m.sessionId, m.characterId);
    GrowthRingData? ring;
    for (final r in rings) {
      if (r.id == m.ringId) ring = r;
    }
    final needsRing =
        kind.isMaster ||
        kind == MilestoneKind.overcome ||
        kind == MilestoneKind.boonFaded ||
        kind == MilestoneKind.bogeyFaded;
    if (needsRing && (ring == null || ring.retired)) {
      await _close(id, accepted: false);
      return MilestoneOutcome.ringGone;
    }

    if (!accept) {
      if (kind.isMaster) await store.bb.setMasterDeclined(ring!, true);
      if (kind == MilestoneKind.boonFaded) {
        await store.bb.restoreBoonNovice(ring!);
      } else if (kind == MilestoneKind.bogeyFaded) {
        await store.bb.setBogeyArc(ring!, falterRun: BoonsBogies.falterRunOf(ring), quiet: true);
      }
      await _close(id, accepted: false);
      return MilestoneOutcome.done;
    }

    switch (kind) {
      case MilestoneKind.newBoon:
      case MilestoneKind.newBogey:
        final p = MilestoneProposal.decode(m.payload);
        if (p == null || p.text.isEmpty) {
          await _close(id, accepted: false);
          return MilestoneOutcome.ringGone;
        }
        final bogey = kind == MilestoneKind.newBogey;
        if (bogey && rings.where((r) => !r.retired && BoonsBogies.isBogey(r)).length >= BoonsBogies.kMaxActiveBogies) {
          return MilestoneOutcome.bogeyCapFull;
        }
        await store.addRing(
          sessionId: m.sessionId,
          characterId: m.characterId,
          content: p.text,
          category: bogey ? BoonsBogies.kCategoryBogey : 'skill',
          sourcePositions: p.sourcePositions,
          metadata: bogey ? BoonsBogies.bogeyMetadata(linkedBoon: p.linkedBoon) : BoonsBogies.boonMetadata(),
        );
      case MilestoneKind.masterBoon:
        await store.bb.crownMaster(
          ring!,
          advance: BoonsBogies.kBoonMasterPasses,
          strength: ring.strength > BoonsBogies.kBoonMasterStrength ? ring.strength : BoonsBogies.kBoonMasterStrength,
        );
      case MilestoneKind.masterBogey:
        await store.bb.crownMaster(
          ring!,
          advance: BoonsBogies.kBogeyMasterFires,
          strength: BoonsBogies.bogeyStrength(BoonsBogies.kBogeyMasterFires),
        );
      case MilestoneKind.overcome:
        await store.retireRing(ring!.id);
      case MilestoneKind.boonFaded:
      case MilestoneKind.bogeyFaded:
        await store.retireRing(ring!.id);
      case MilestoneKind.sceneLeft:
        break;
    }
    await _close(id, accepted: true);
    return MilestoneOutcome.done;
  }

  Future<List<String>> invalidatePendingFrom(String sessionId, int fromPosition) {
    final run = _proposals.then((_) => _invalidatePendingFrom(sessionId, fromPosition));
    _proposals = run.then<void>(
      (_) {},
      onError: (Object e) {
        debugPrint('[Milestones] rewrite sweep failed: $e');
      },
    );
    return run;
  }

  Future<List<String>> _invalidatePendingFrom(String sessionId, int fromPosition) async {
    final db = getDb();
    if (db == null) return const [];
    final live = {for (final r in await db.getGrowthRingsForSession(sessionId)) r.id};
    final pending = await (db.select(
      db.growthMoments,
    )..where((m) => m.sessionId.equals(sessionId) & m.status.equals('pending'))).get();
    final dropped = <String>[];
    for (final m in pending) {
      if (_deciding.contains(m.id)) continue;
      final cites = MilestoneProposal.decode(m.payload)?.sourcePositions.any((p) => p >= fromPosition) ?? false;
      final ringGone = m.ringId != null && !live.contains(m.ringId);
      if (!cites && !ringGone) continue;
      final n = await (db.delete(db.growthMoments)..where((g) => g.id.equals(m.id) & g.status.equals('pending'))).go();
      if (n > 0) dropped.add(m.id);
    }
    if (dropped.isNotEmpty) {
      debugPrint('[Milestones] rewrite at $fromPosition dropped $dropped');
    }
    return dropped;
  }

  Future<List<GrowthMomentData>> _pending(AppDatabase db, String sessionId, String characterId) =>
      (db.select(db.growthMoments)..where(
            (m) => m.sessionId.equals(sessionId) & m.characterId.equals(characterId) & m.status.equals('pending'),
          ))
          .get();

  Future<void> _close(String id, {required bool accepted}) =>
      _write(id, GrowthMomentsCompanion(status: Value(accepted ? 'accepted' : 'rejected'), seen: const Value(true)));

  Future<void> _write(String id, GrowthMomentsCompanion row) async {
    final db = getDb();
    if (db == null) return;
    await (db.update(db.growthMoments)..where((m) => m.id.equals(id))).write(row);
  }
}
