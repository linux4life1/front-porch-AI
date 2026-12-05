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

/// The bogey half of [GrowthStore]'s writes (docs/design/boons-and-bogies.md
/// §6): the roll's gauge and fire, the delivered/cleared slot, and the
/// Growth pass's coping verdict.
///
/// The slot writes patch the store's cache as well as the row. The roll gate
/// and the reply's nudge both read the cache, and a cache still holding a
/// delivered-but-cleared nudge put the flaw into every reply — and blocked
/// every roll — until some unrelated refresh came along.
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

  /// See [GrowthBbWriter.recordBogeyGauge] — one reply's gauge movement.
  Future<void> recordGauge(
    GrowthRingData ring, {
    required int pressure,
    required int cooldown,
  }) => _writer.recordBogeyGauge(ring, pressure: pressure, cooldown: cooldown);

  /// See [GrowthBbWriter.setBogeyArc] — the falter streak and the quiet flag.
  ///
  /// No cache patch here on purpose: both live in the row's `metadata`, and
  /// the turn that writes them refreshes the desk's cache before the reply is
  /// built (`BogeyRolls.rollTurn`), so the next read sees the new arc.
  /// Patching the ring this call started from would only re-cache the stale
  /// metadata.
  Future<void> setArc(
    GrowthRingData ring, {
    required int falterRun,
    required bool quiet,
  }) => _writer.setBogeyArc(ring, falterRun: falterRun, quiet: quiet);

  /// See [GrowthBbWriter.fireBogey] — a staged beat parks its line.
  ///
  /// Plot-driven staging passes [advance] unchanged: being asked to show a
  /// flaw is not evidence about it. [stumble] and [cope] move the tally.
  Future<void> fire(
    GrowthRingData ring, {
    required String text,
    required int cooldown,
    required int advance,
  }) =>
      _writer.fireBogey(ring, text: text, cooldown: cooldown, advance: advance);

  /// See [GrowthBbWriter.stumbleBogey] — a beat that was met by falling for
  /// the flaw steps the tally up. The cache moves with the row, or the
  /// reply's own prompt reads the count that was true before the beat.
  Future<void> stumble(GrowthRingData ring, {required int advance}) async {
    await _writer.stumbleBogey(ring, advance: advance);
    _patch(
      ring.copyWith(
        advanceCount: advance,
        strength: BoonsBogies.bogeyStrength(advance),
      ),
    );
  }

  /// The prompt builder consumed the parked nudge.
  Future<void> markDelivered(GrowthRingData ring) async {
    await _writer.markBogeyDelivered(ring);
    _patch(ring.copyWith(bogeyDelivered: true));
  }

  /// The next user turn: the slot reads free to the next roll.
  Future<void> clearDelivered(GrowthRingData ring) async {
    await _writer.clearDeliveredBogey(ring);
    _patch(
      ring.copyWith(bogeyPending: const Value(null), bogeyDelivered: false),
    );
  }

  /// One coping verdict per ring id (§3 absence amendment): each cited
  /// bogey wears down through [GrowthBbWriter.fadeBogey], undo snapshot
  /// included — one step, or two while its linked boon is Master (phase
  /// 7). Silence never reaches here — it holds the flaw.
  ///
  /// Returns every cited bogey with its count before and after, which of
  /// those are Master-linked (the Overcome offer), and which crossed down
  /// to zero fires (the fade card). A flaw born at 0 is in neither ask.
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
      // A declined Master re-arms once the flaw falls back below the re-arm
      // count; climbing to Master again then asks again (§3.2).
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

  /// Remember the message positions this cope already applied, and the fire
  /// count it left, so the other wearer (the beat, or a later pass) does
  /// not step the flaw again for the same reply.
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

  /// The user's linked-boon pick for [ring] (null unlinks).
  Future<void> setLink(GrowthRingData ring, String? boonRingId) =>
      _writer.setBogeyLink(ring, boonRingId);
}

/// One bogey a cope touched: the ring as it was, and its fire count before
/// and after the cope. Master-linked rows are the Overcome offer.
typedef MasterLinkedCope = ({GrowthRingData ring, int before, int after});

/// What one [GrowthBogeyStore.cope] did.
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
