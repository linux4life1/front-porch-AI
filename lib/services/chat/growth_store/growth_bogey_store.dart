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

import 'package:drift/drift.dart' show Value;
import 'package:front_porch_ai/database/database.dart';

import '../growth_bb_link.dart';
import '../growth_boons_bogies.dart';
import 'growth_bb_writer.dart';

class GrowthBogeyStore {
  GrowthBogeyStore({
    required GrowthBbWriter writer,
    required Future<List<GrowthRingData>> Function(String, String) ringsFor,
    required void Function(GrowthRingData) patchCached,
  }) : _writer = writer,
       _ringsFor = ringsFor,
       _patch = patchCached;

  final GrowthBbWriter _writer;
  final Future<List<GrowthRingData>> Function(String, String) _ringsFor;
  final void Function(GrowthRingData) _patch;

  Future<void> recordGauge(
    GrowthRingData ring, {
    required int pressure,
    required int cooldown,
  }) => _writer.recordBogeyGauge(ring, pressure: pressure, cooldown: cooldown);

  Future<void> setArc(
    GrowthRingData ring, {
    required int falterRun,
    required bool quiet,
  }) => _writer.setBogeyArc(ring, falterRun: falterRun, quiet: quiet);

  Future<void> setMisses(GrowthRingData ring, int misses) =>
      _writer.setMisses(ring.id, misses);

  Future<void> fire(
    GrowthRingData ring, {
    required String text,
    required int cooldown,
    required int advance,
  }) =>
      _writer.fireBogey(ring, text: text, cooldown: cooldown, advance: advance);

  Future<void> stumble(GrowthRingData ring, {required int advance}) async {
    await _writer.stumbleBogey(ring, advance: advance);
    _patch(
      ring.copyWith(
        advanceCount: advance,
        strength: BoonsBogies.bogeyStrength(advance),
      ),
    );
  }

  Future<void> markDelivered(GrowthRingData ring) async {
    await _writer.markBogeyDelivered(ring);
    _patch(ring.copyWith(bogeyDelivered: true));
  }

  Future<void> clearDelivered(GrowthRingData ring) async {
    await _writer.clearDeliveredBogey(ring);
    _patch(
      ring.copyWith(bogeyPending: const Value(null), bogeyDelivered: false),
    );
  }

  Future<CopeResult> cope(
    String sessionId,
    String characterId,
    Set<String> ringIds,
  ) async {
    if (ringIds.isEmpty) return CopeResult.empty;
    final rings = await _ringsFor(sessionId, characterId);
    final steps = <MasterLinkedCope>[];
    final linked = <MasterLinkedCope>[];
    final toZero = <MasterLinkedCope>[];
    for (final ring in rings) {
      if (ring.retired || !ringIds.contains(ring.id)) continue;
      if (!BoonsBogies.isBogey(ring)) continue;
      final n = BoonLink.copeStepsFor(ring, rings);
      final before = ring.advanceCount;
      final faded = await _writer.fadeBogey(ring, steps: n);
      final after = faded
          ? BoonsBogies.fadedBogeyAdvance(before, steps: n)
          : before;
      if (faded &&
          ring.masterDeclined &&
          after < BoonsBogies.kBogeyMasterRearmBelow) {
        await _writer.setMasterDeclined(ring, false);
      }
      final step = (ring: ring, before: before, after: after);
      steps.add(step);
      if (BoonLink.masterLinked(ring, rings)) linked.add(step);
      if (before > 0 && after == 0) toZero.add(step);
    }
    return CopeResult(steps: steps, linked: linked, toZero: toZero);
  }

  Future<void> noteCoped(
    String ringId,
    List<int> positions, {
    required int advance,
  }) {
    if (positions.isEmpty) return Future.value();
    return _writer.patchBb(ringId, (bb) {
      final prior = <int>{
        for (final p in (bb[BoonsBogies.kCopeAtKey] as List? ?? const []))
          if (p is num) p.toInt(),
      }..addAll(positions);
      final sorted = prior.toList()..sort();
      bb[BoonsBogies.kCopeAtKey] = sorted;
      bb[BoonsBogies.kCopeAdvanceKey] = advance;
    });
  }

  Future<void> setLink(GrowthRingData ring, String? boonRingId) =>
      _writer.setBogeyLink(ring, boonRingId);
}

typedef MasterLinkedCope = ({GrowthRingData ring, int before, int after});

class CopeResult {
  const CopeResult({
    required this.steps,
    required this.linked,
    required this.toZero,
  });

  static const empty = CopeResult(steps: [], linked: [], toZero: []);

  final List<MasterLinkedCope> steps;
  final List<MasterLinkedCope> linked;
  final List<MasterLinkedCope> toZero;
}
