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

import 'package:front_porch_ai/utils/utils.dart';
import 'package:front_porch_ai/database/database.dart';
import 'growth_boons_bogies.dart';
import 'growth_ops.dart' show hasGrowthMacros;
import 'growth_physics.dart';
import 'growth_store/growth_bb_writer.dart';
import 'growth_store/growth_bogey_store.dart';
import 'growth_store/growth_ring_codec.dart';
import 'growth_store/growth_ring_deleter.dart';
import 'growth_store/growth_ring_writer.dart';

class GrowthStore {
  final AppDatabase? Function() getDb;

  final String Function(String characterId, String text)? resolveMacros;

  GrowthStore({required this.getDb, this.resolveMacros});

  BbCapHold? bbCapHold;

  String _resolved(String characterId, String text) => resolveMacros == null ? text : resolveMacros!(characterId, text);

  late final GrowthRingWriter _writer = GrowthRingWriter(getDb: getDb, resolve: _resolved);

  late final GrowthRingDeleter _deleter = GrowthRingDeleter(getDb: getDb);

  String? _cacheSessionId;
  final Map<String, List<GrowthRingData>> _ringCache = {};
  int _cursorCache = 0;
  int _kitSeedCache = 0;

  int _refreshEpoch = 0;

  final Map<String, (String, String)> _legacyCache = {};

  void invalidate() {
    _refreshEpoch++;
    _cacheSessionId = null;
    _ringCache.clear();
    _legacyCache.clear();
    _cursorCache = 0;
    _kitSeedCache = 0;
  }

  Future<void> refresh(
    String sessionId, {
    required List<String> charIds,
    String? activeCharId,
    bool isGroup = false,
  }) async {
    final db = getDb();
    if (db == null) return;
    final epoch = ++_refreshEpoch;
    final rings = <String, List<GrowthRingData>>{};
    for (final id in charIds) {
      if (id.isEmpty) continue;
      var loaded = await db.getGrowthRings(sessionId, id);
      if (resolveMacros != null && loaded.any((r) => hasGrowthMacros(r.content))) {
        for (final ring in loaded) {
          final healed = _resolved(id, ring.content);
          if (healed != ring.content) {
            await db.updateGrowthRing(ring.id, GrowthRingsCompanion(content: Value(healed)));
          }
        }
        loaded = await db.getGrowthRings(sessionId, id);
      }
      rings[id] = loaded;
    }

    final legacy = <String, (String, String)>{};
    try {
      final session = await db.getSessionById(sessionId);
      if (session != null) {
        if (isGroup) {
          final pers = parseEvolvedJsonMap(session.groupEvolvedPersonalities);
          final scen = parseEvolvedJsonMap(session.groupEvolvedScenarios);
          for (final id in charIds) {
            final p = pers[id] ?? '';
            final s = scen[id] ?? '';
            if (p.isNotEmpty || s.isNotEmpty) legacy[id] = (p, s);
          }
        } else if (activeCharId != null && activeCharId.isNotEmpty) {
          final p = session.evolvedPersonality;
          final s = session.evolvedScenario;
          if (p.isNotEmpty || s.isNotEmpty) legacy[activeCharId] = (p, s);
        }
      }
    } catch (_) { /* no-op */ }

    final cursor = await db.getGrowthCursor(sessionId);
    final kitSeed = await db.getKitSeedState(sessionId);

    if (epoch != _refreshEpoch) return;
    _cacheSessionId = sessionId;
    _ringCache
      ..clear()
      ..addAll(rings);
    _legacyCache
      ..clear()
      ..addAll(legacy);
    _cursorCache = cursor;
    _kitSeedCache = kitSeed;
  }

  bool _cacheValid(String? sessionId) => sessionId != null && sessionId == _cacheSessionId;

  List<GrowthRingData> activeRingsFor(String? sessionId, String characterId) {
    if (!_cacheValid(sessionId)) return const [];
    return (_ringCache[characterId] ?? const []).where((r) => !r.retired).toList();
  }

  Future<void> reloadOwner(String sessionId, String characterId) async {
    final db = getDb();
    if (db == null || !_cacheValid(sessionId)) return;
    _ringCache[characterId] = await db.getGrowthRings(sessionId, characterId);
  }

  List<GrowthRingData> allRingsFor(String? sessionId, String characterId) {
    if (!_cacheValid(sessionId)) return const [];
    return List.unmodifiable(_ringCache[characterId] ?? const []);
  }

  (String, String)? legacyBlobFor(String? sessionId, String characterId) {
    if (!_cacheValid(sessionId)) return null;
    return _legacyCache[characterId];
  }

  Future<List<GrowthRingData>> ringsFor(String sessionId, String characterId) async {
    final db = getDb();
    if (db == null) return const [];
    return db.getGrowthRings(sessionId, characterId);
  }

  Future<int> cursorFor(String sessionId) async => (await getDb()?.getGrowthCursor(sessionId)) ?? 0;

  int cursorCachedFor(String? sessionId) => _cacheValid(sessionId) ? _cursorCache : 0;

  Future<void> setCursor(String sessionId, int cursor) async {
    await getDb()?.setGrowthCursor(sessionId, cursor);
    if (_cacheValid(sessionId)) _cursorCache = cursor;
  }

  int kitSeedStateCachedFor(String? sessionId) => _cacheValid(sessionId) ? _kitSeedCache : 0;

  Future<void> setKitSeedState(String sessionId, int state) async {
    await getDb()?.setKitSeedState(sessionId, state);
    if (_cacheValid(sessionId)) _kitSeedCache = state;
  }

  static List<int> mergedReceipts(GrowthRingData ring, List<int> extra) => mergedGrowthReceipts(ring, extra);

  static List<int> receiptsOf(GrowthRingData ring) => decodeReceiptIds(ring.sourceMessageIds);

  Future<void> addRing({
    required String sessionId,
    required String characterId,
    required String content,
    required String category,
    List<int> sourcePositions = const [],
    double strength = GrowthPhysics.kNewRingStrength,
    bool pinned = false,
    bool retired = false,
    String? metadata,
    int advanceCount = 0,
  }) => _writer.addRing(
    sessionId: sessionId,
    characterId: characterId,
    content: content,
    category: category,
    sourcePositions: sourcePositions,
    strength: strength,
    pinned: pinned,
    retired: retired,
    metadata: metadata,
    advanceCount: advanceCount,
    onBbCap: bbCapHold,
  );

  Future<void> reinforceBoon(
    GrowthRingData ring, {
    required int advanceCount,
    required String metadata,
    List<int> sourcePositions = const [],
  }) => _writer.reinforceBoon(ring, advanceCount: advanceCount, metadata: metadata, sourcePositions: sourcePositions);

  Future<void> reinforceBogey(
    GrowthRingData ring, {
    required int advanceCount,
    required String metadata,
    List<int> sourcePositions = const [],
  }) => _writer.reinforceBogey(ring, advanceCount: advanceCount, metadata: metadata, sourcePositions: sourcePositions);

  Future<void> restoreUndo(GrowthRingData ring, BbUndo undo) => _writer.restoreUndo(ring, undo);

  GrowthBbWriter get bb => _writer.bb;

  late final GrowthBogeyStore bogeys = GrowthBogeyStore(
    writer: _writer.bb,
    ringsFor: ringsFor,
    patchCached: _patchCached,
  );

  void _patchCached(GrowthRingData next) {
    if (!_cacheValid(next.sessionId)) return;
    final rows = _ringCache[next.characterId];
    if (rows == null) return;
    _ringCache[next.characterId] = [for (final r in rows) r.id == next.id ? next : r];
  }

  Future<void> reinforceRing(GrowthRingData ring, {List<int> sourcePositions = const []}) =>
      _writer.reinforceRing(ring, sourcePositions: sourcePositions);

  Future<void> reviseRing(GrowthRingData ring, {required String content, String? category, String? metadata}) =>
      _writer.reviseRing(ring, content: content, category: category, metadata: metadata);

  Future<void> retireRing(String id) => _writer.retireRing(id);

  Future<void> unretireRing(GrowthRingData ring) => _writer.unretireRing(ring);

  Future<void> setPinned(String id, bool pinned) => _writer.setPinned(id, pinned);

  Future<void> deleteRing(String id, {required String caller}) => _deleter.deleteRing(id, caller: caller);

  Future<int> invalidateRingsCitingFrom(String sessionId, int fromPosition, {required String caller}) async {
    final removed = await _deleter.invalidateRingsCitingFrom(sessionId, fromPosition, caller: caller);
    if (removed > 0 && _cacheValid(sessionId)) {
      invalidate();
    }
    return removed;
  }

  Future<void> deleteAllFor(String sessionId, String characterId, {required String caller}) =>
      _deleter.deleteAllFor(sessionId, characterId, caller: caller);

  Future<List<GrowthRingData>> fadeUnreinforced(String sessionId, String characterId, Set<String> reinforcedIds) =>
      _writer.fadeUnreinforced(sessionId, characterId, reinforcedIds);

  Future<void> archiveLegacyBlob(String sessionId, String characterId, {required bool isGroup}) async {
    final blob = _legacyCache[characterId];
    if (blob == null) return;
    final (pers, scen) = blob;
    final text = [if (pers.isNotEmpty) pers, if (scen.isNotEmpty) scen].join('\n\n');
    if (text.isNotEmpty) {
      await addRing(
        sessionId: sessionId,
        characterId: characterId,
        content: text,
        category: GrowthPhysics.kArchiveCategory,
        pinned: true,
        retired: true,
      );
    }
    await discardLegacyBlob(sessionId, characterId, isGroup: isGroup);
  }

  Future<void> discardLegacyBlob(String sessionId, String characterId, {required bool isGroup}) async {
    final cleared = await _writer.clearLegacyColumns(sessionId, characterId, isGroup: isGroup);
    if (cleared) _legacyCache.remove(characterId);
  }

  Future<void> copySessionTo(String fromSessionId, String toSessionId, {required int cursor}) =>
      _writer.copySessionTo(fromSessionId, toSessionId, cursor: cursor);

  Future<void> carryOwnerGrowth({
    required String fromSessionId,
    required String fromCharId,
    required String toSessionId,
    required String toCharId,
    required bool fromIsGroup,
    required bool toIsGroup,
  }) => _writer.carryOwnerGrowth(
    fromSessionId: fromSessionId,
    fromCharId: fromCharId,
    toSessionId: toSessionId,
    toCharId: toCharId,
    fromIsGroup: fromIsGroup,
    toIsGroup: toIsGroup,
  );
}
