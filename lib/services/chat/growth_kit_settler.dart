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

import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/services/chat/growth_kit_seed.dart';
import 'package:front_porch_ai/services/chat/growth_store.dart';
import 'package:front_porch_ai/services/storage/settings/memory_settings.dart';

class GrowthKitSettler {
  GrowthKitSettler({
    required this.store,
    required this.currentSessionId,
    required this.castCards,
    required this.characterIdFor,
    required this.memorySettings,
    required this.bbEnabledFor,
    required this.refreshCache,
    required this.notify,
  });

  final GrowthStore Function() store;
  final String? Function() currentSessionId;

  final List<CharacterCard> Function() castCards;
  final String Function(CharacterCard) characterIdFor;
  final MemorySettings Function() memorySettings;

  final bool Function(String ownerId) bbEnabledFor;
  final Future<void> Function() refreshCache;
  final void Function() notify;

  GrowthStore get _store => store();

  bool get _featureOn => memorySettings().characterEvolutionEnabled && memorySettings().boonsBogiesEnabled;

  KitOffer? get offer => _offer;
  KitOffer? _offer;

  int _epoch = 0;
  int bumpEpoch() => ++_epoch;

  Future<void> settle(String sessionId, List<CharacterCard> cast, int epoch) async {
    void stamp(KitOffer? o) {
      if (epoch == _epoch) _offer = o;
    }

    if (!_featureOn) {
      stamp(null);
      return;
    }
    final withKit = cast.where(GrowthKitSeed.hasKit).toList();
    if (withKit.isEmpty) {
      stamp(null);
      return;
    }
    final state = _store.kitSeedStateCachedFor(sessionId);
    if (state != GrowthKitSeed.kStateUnsettled) {
      stamp(null);
      final wrote = await KitSeen.exclusive(() => _catchUp(sessionId, withKit, declined: state == 2));
      if (wrote && epoch == _epoch) notify();
      return;
    }
    final hasRings = cast.any(
      (c) => characterIdFor(c).isNotEmpty && _store.activeRingsFor(sessionId, characterIdFor(c)).isNotEmpty,
    );
    switch (GrowthKitSeed.decide(state: GrowthKitSeed.kStateUnsettled, castHasKit: true, sessionHasRings: hasRings)) {
      case KitAction.autoSeed:
        await KitSeen.exclusive(() => _seedCastKits(sessionId, withKit));
        await _store.setKitSeedState(sessionId, GrowthKitSeed.kStateSettled);
        stamp(null);
        if (epoch == _epoch) notify();
      case KitAction.offer:
        stamp(
          KitOffer(
            names: [for (final c in withKit) c.name],
            entryCount: withKit.fold(0, (n, c) => n + GrowthKitSeed.kitOf(c).length),
          ),
        );
      case KitAction.none:
        break;
    }
  }

  Future<bool> _catchUp(String sessionId, List<CharacterCard> withKit, {required bool declined}) async {
    final db = _store.getDb();
    if (db == null) return false;
    final stored = await KitSeen.read(db, sessionId);
    final seen = {...?stored};
    var wrote = false;
    for (final card in withKit) {
      final id = characterIdFor(card);
      if (id.isEmpty || !bbEnabledFor(id)) continue;
      final kit = GrowthKitSeed.kitOf(card);
      final known =
          seen[id] ??
          (declined
              ? KitSeen.keysOf(kit)
              : {for (final r in _store.allRingsFor(sessionId, id)) GrowthKitSeed.sameTextKey(r.content)});
      final fresh = [
        for (final e in kit)
          if (!known.contains(GrowthKitSeed.sameTextKey(e.text))) e,
      ];
      final active = _store.activeRingsFor(sessionId, id);
      final plan = GrowthKitSeed.planAdditions(added: fresh, activeRings: active);
      await _write(sessionId, id, plan);
      wrote |= plan.isNotEmpty;
      final live = {for (final r in _store.activeRingsFor(sessionId, id)) GrowthKitSeed.sameTextKey(r.content)};
      seen[id] = {
        ...known,
        for (final e in fresh)
          if (live.contains(GrowthKitSeed.sameTextKey(e.text))) GrowthKitSeed.sameTextKey(e.text),
      };
    }
    if (stored == null || seen.toString() != stored.toString()) {
      await KitSeen.write(db, sessionId, seen);
    }
    return wrote;
  }

  Future<void> _write(String sessionId, String ownerId, List<KitSeedRing> plan) async {
    for (final r in plan) {
      await _store.addRing(
        sessionId: sessionId,
        characterId: ownerId,
        content: r.characterText,
        category: r.category,
        strength: r.strength,
        pinned: r.pinned,
        metadata: r.metadata,
        advanceCount: r.advanceCount,
      );
    }
    if (plan.isNotEmpty) await _store.reloadOwner(sessionId, ownerId);
  }

  Future<void> _seedCastKits(String sessionId, List<CharacterCard> cast) async {
    final db = _store.getDb();
    final seen = {...?(db == null ? null : await KitSeen.read(db, sessionId))};
    for (final card in cast) {
      final id = characterIdFor(card);
      if (id.isEmpty) continue;
      final plan = GrowthKitSeed.planOwner(
        kit: card.frontPorchExtensions?.traitKit ?? const [],
        activeRings: _store.activeRingsFor(sessionId, id),
      );
      for (final r in plan) {
        await _store.addRing(
          sessionId: sessionId,
          characterId: id,
          content: r.characterText,
          category: r.category,
          strength: r.strength,
          pinned: r.pinned,
          metadata: r.metadata,
          advanceCount: r.advanceCount,
        );
      }
      await _store.reloadOwner(sessionId, id);
      seen[id] = {...?seen[id], ...KitSeen.keysOf(GrowthKitSeed.kitOf(card))};
    }
    if (db != null) await KitSeen.write(db, sessionId, seen);
  }

  bool get replayAvailable {
    if (currentSessionId() == null || !_featureOn) return false;
    return castCards().any(GrowthKitSeed.hasKit);
  }

  Future<void> accept() async {
    final sessionId = currentSessionId();
    if (sessionId == null) return;
    await KitSeen.exclusive(() => _seedCastKits(sessionId, castCards().where(GrowthKitSeed.hasKit).toList()));
    await _store.setKitSeedState(sessionId, GrowthKitSeed.kStateSettled);
    await refreshCache();
    notify();
  }

  Future<void> decline() async {
    final sessionId = currentSessionId();
    if (sessionId == null) return;
    await _store.setKitSeedState(sessionId, GrowthKitSeed.kStateDeclined);
    final db = _store.getDb();
    if (db != null) {
      await KitSeen.exclusive(() async {
        final seen = {...?(await KitSeen.read(db, sessionId))};
        for (final card in castCards().where(GrowthKitSeed.hasKit)) {
          final id = characterIdFor(card);
          if (id.isEmpty) continue;
          seen[id] = {...?seen[id], ...KitSeen.keysOf(GrowthKitSeed.kitOf(card))};
        }
        await KitSeen.write(db, sessionId, seen);
      });
    }
    _offer = null;
    notify();
  }

  Future<void> offerAgain() async {
    final sessionId = currentSessionId();
    if (sessionId == null) return;
    await _store.setKitSeedState(sessionId, GrowthKitSeed.kStateUnsettled);
    await refreshCache();
    notify();
  }
}
