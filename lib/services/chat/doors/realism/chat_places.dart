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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/place_factory.dart';
import 'package:front_porch_ai/services/world_chain.dart';
import 'package:front_porch_ai/services/world_repository.dart';

class ChatPlaces {
  ChatPlaces(this._g);

  final RealismGraph _g;

  ChatPlaceSlots slots = const ChatPlaceSlots();

  BiomeSchedule biomes = const BiomeSchedule();

  final SceneMoveState sceneMoves = SceneMoveState();

  WorldRepository get _worldRepository => _g.deps.services.worlds;
  String? get _sessionId => _g.session.currentSessionId;
  TimeService get _timeService => _g.time;

  String? get primaryId => slots.primaryId;

  Future<void> reload() async {
    final sid = _sessionId;
    if (sid == null) {
      slots = const ChatPlaceSlots();
      biomes = const BiomeSchedule();
      return;
    }
    final session = _g.session;
    try {
      final refs = session.activeGroup == null
          ? (session.activeCharacter?.worldNames ?? const <String>[])
          : const <String>[];
      final loreRefs = session.activeGroup == null ? session.activeCharacter?.loreWorldNames : null;
      if (refs.isNotEmpty || (loreRefs?.isNotEmpty ?? false)) {
        await _worldRepository.backfillChatWorldsFromCharacter(
          chatId: sid,
          characterWorldRefs: refs,
          characterLoreRefs: loreRefs,
        );
      }
      final attached = await _worldRepository.getChatWorldAttachments(sid);
      slots = ChatPlaceSlots(primaryId: attached.primaryId, loreIds: List.unmodifiable(attached.loreIds));
    } catch (e) {
      debugPrint('[Chat] chat world load failed: $e');
      slots = const ChatPlaceSlots();
    }
    await _reloadBiomeSchedule();
  }

  Future<void> _reloadBiomeSchedule() async {
    final sid = _sessionId;
    if (sid == null) {
      biomes = const BiomeSchedule();
      return;
    }
    try {
      final rows = await _worldRepository.getChatBiomeSpanRows(sid);
      biomes = BiomeSchedule.fromJsonSpans(rows: rows, worldDefault: _worldDefaultBiome);
    } catch (e) {
      debugPrint('[Chat] biome schedule load failed: $e');
      biomes = BiomeSchedule(worldDefault: _worldDefaultBiome);
    }
  }

  Future<void> setChatWorldIds(List<String> worldIds) async {
    final sid = _sessionId;
    if (sid == null) return;
    final currentPrimary = slots.primaryId;
    if (currentPrimary != null && worldIds.contains(currentPrimary)) {
      await setChatPlaceSlots(
        primaryId: currentPrimary,
        loreIds: [
          for (final id in worldIds)
            if (id != currentPrimary) id,
        ],
      );
      return;
    }
    if (currentPrimary == null) {
      final partition = partitionLinkedPlaces(
        worldIds: worldIds,
        isClimateEnabled: (id) => _worldRepository.climateAuthorFor(id) != null,
      );
      await setChatPlaceSlots(primaryId: partition.primaryId, loreIds: partition.loreIds);
      return;
    }
    await setChatPlaceSlots(primaryId: null, loreIds: worldIds);
  }

  Future<void> setChatPlaceSlots({String? primaryId, List<String> loreIds = const []}) async {
    final sid = _sessionId;
    if (sid == null) return;
    final oldAuthorId = slots.primaryId == null ? null : _worldRepository.climateAuthorFor(slots.primaryId!)?.id;
    await _worldRepository.setChatWorldAttachments(sid, primaryId: primaryId, loreIds: loreIds);
    final resolvedPrimary = (primaryId != null && primaryId.isNotEmpty) ? primaryId : null;
    if (resolvedPrimary != slots.primaryId) {
      sceneMoves.settingChanged();
    }
    slots = ChatPlaceSlots(
      primaryId: resolvedPrimary,
      loreIds: List.unmodifiable([
        for (final id in loreIds)
          if (id.isNotEmpty && id != resolvedPrimary) id,
      ]),
    );
    final newAuthor = resolvedPrimary == null ? null : _worldRepository.climateAuthorFor(resolvedPrimary);
    if (newAuthor != null && newAuthor.id != oldAuthorId) {
      final day = _timeService.dayCount < 1 ? 1 : _timeService.dayCount;
      if (oldAuthorId != null && day > 1) {
        final rows = await _worldRepository.getChatBiomeSpanRows(sid);
        if (!rows.any((r) => r.effectiveFromDay == 1)) {
          final oldAuthor = _worldRepository.worldById(oldAuthorId);
          if (oldAuthor != null) {
            await _worldRepository.setChatBiome(chatId: sid, dayCount: 1, biome: biomeOfAuthor(oldAuthor));
          }
        }
      }
      await _worldRepository.setChatBiome(chatId: sid, dayCount: day, biome: biomeOfAuthor(newAuthor));
    }
    await _reloadBiomeSchedule();
    _g.deps.notify();
  }

  Future<void> setChatClimate(Biome biome) async {
    final sid = _sessionId;
    if (sid == null) return;
    final chain = slots.primaryId == null ? const <World>[] : _worldRepository.chainFor(slots.primaryId!);
    if (!chainAllowsClimate(chain)) return;
    final day = _timeService.dayCount < 1 ? 1 : _timeService.dayCount;
    await _worldRepository.setChatBiome(chatId: sid, dayCount: day, biome: biome);
    await _reloadBiomeSchedule();
    _g.deps.notify();
  }

  Biome biomeOfAuthor(World w) {
    if (w.biomeId == null && w.biomeJson == null) return Biome.temperate;
    final b = Biome.resolve(biomeId: w.biomeId, biomeJson: w.biomeJson);
    return w.biomeJson != null ? b.withId('world:${w.id}') : b;
  }

  Biome get _worldDefaultBiome {
    final id = slots.primaryId;
    if (id == null) return Biome.temperate;
    final w = _worldRepository.climateAuthorFor(id);
    if (w == null) return Biome.temperate;
    return biomeOfAuthor(w);
  }

  void flagSuggestedPlaceMove(String id) {
    if (id.isEmpty || id == primaryId) return;
    final name = _worldRepository.worldById(id)?.name ?? id;
    sceneMoves.pending = PendingPlaceMove(id: id, name: name);
    _g.deps.notify();
  }

  Future<void> acceptPlaceMove() async {
    final move = sceneMoves.pending;
    if (move == null) return;
    final old = primaryId;
    await setChatPlaceSlots(
      primaryId: move.id,
      loreIds: [
        if (old != null && old != move.id) old,
        for (final l in slots.loreIds)
          if (l != move.id && l != old) l,
      ],
    );
  }

  void declinePlaceMove() {
    final move = sceneMoves.pending;
    if (move == null) return;
    sceneMoves.decline(move.id, primaryId);
    _g.deps.notify();
  }

  void flagSuggestedPlaceMint(String name, String descriptor) {
    if (name.trim().isEmpty) return;
    // library already holds on another branch — that arrival rides the
    final existing = _existingWorldNamed(name);
    if (existing != null) {
      debugPrint(
        '[Realism:Mint] "$name" already exists (${existing.id}) — '
        'offering the move instead',
      );
      if (sceneMoves.isDeclined(existing.id)) return;
      flagSuggestedPlaceMove(existing.id); // drops it when already there
      return;
    }
    final setting = primaryId == null ? null : _worldRepository.worldById(primaryId!);
    sceneMoves.mints.pending = ProposedPlace(
      name: name.trim(),
      descriptor: descriptor.trim(),
      settingName: setting?.name ?? '',
    );
    debugPrint('[Realism:Mint] suggested place pending: $name');
    _g.deps.notify();
  }

  World? _existingWorldNamed(String name) {
    final want = placeNameKey(name);
    final matches = _worldRepository.worlds.where((w) => placeNameKey(w.name) == want).toList();
    if (matches.isEmpty) return null;
    final setting = primaryId == null ? null : _worldRepository.worldById(primaryId!);
    if (setting == null) return matches.first;
    final reachable = reachablePlaces(
      setting,
      _worldRepository.placeWorlds,
      _worldRepository.worldById,
    ).map((w) => w.id).toSet();
    return matches.firstWhere((w) => reachable.contains(w.id), orElse: () => matches.first);
  }

  Future<PlaceMintResult> acceptMintedPlace({required bool alsoMove}) async {
    final proposal = sceneMoves.mints.pending;
    final settingId = primaryId;
    if (proposal == null) {
      return const PlaceMintResult.failure('nothing is being proposed');
    }
    final setting = settingId == null ? null : _worldRepository.worldById(settingId);
    if (setting == null) {
      sceneMoves.mints.resolve();
      _g.deps.notify();
      return const PlaceMintResult.failure('the scene has no setting to place it under');
    }
    final messages = _g.session.messages;
    final grounding = [
      for (final m in messages.length <= 6 ? messages : messages.sublist(messages.length - 6))
        if (m.displayText.trim().isNotEmpty) m.displayText.trim(),
    ].join('\n');
    final transport = _g.transport;
    final factory = PlaceFactory(
      _worldRepository,
      fireToolEval: transport.fireToolEval,
      fireTextEval: (p, {onChunk}) => _g.transport.fireLLMEval(p, onChunk: onChunk),
      probe: transport.probe,
      getBackendIdentity: () => transport.backendIdentity,
    );
    final result = await factory.mint(
      name: proposal.name,
      descriptor: proposal.descriptor,
      setting: setting,
      sceneGrounding: grounding,
    );
    sceneMoves.mints.resolve();
    if (result.ok && alsoMove && result.world != null) {
      await setChatPlaceSlots(
        primaryId: result.world!.id,
        loreIds: [
          setting.id,
          for (final l in slots.loreIds)
            if (l != setting.id) l,
        ],
      );
    }
    _g.deps.notify();
    return result;
  }

  void ignoreMintedPlace() {
    final proposal = sceneMoves.mints.pending;
    if (proposal == null) return;
    sceneMoves.mints.ignore(proposal.name);
    _g.deps.notify();
  }
}
