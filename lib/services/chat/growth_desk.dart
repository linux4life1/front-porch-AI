// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/database/database.dart' show GrowthRingData;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/growth_ops.dart';
import 'package:front_porch_ai/services/chat/growth_physics.dart';
import 'package:front_porch_ai/services/chat/growth_bb_expiry.dart';
import 'package:front_porch_ai/services/chat/growth_boons_bogies.dart';
import 'package:front_porch_ai/services/chat/growth_review.dart';
import 'package:front_porch_ai/services/chat/growth_kit_seed.dart';
import 'package:front_porch_ai/services/chat/growth_kit_settler.dart';
import 'package:front_porch_ai/services/chat/growth_service.dart';
import 'package:front_porch_ai/services/chat/growth_store.dart';
import 'package:front_porch_ai/services/chat/journal_maintenance.dart';
import 'package:front_porch_ai/services/chat/journal_physics.dart';
import 'package:front_porch_ai/services/chat/salience_kick_gate.dart';
import 'package:front_porch_ai/services/macro_resolver.dart';
import 'package:front_porch_ai/services/storage/settings/memory_settings.dart';

class GrowthDesk {
  GrowthDesk({
    required this.messages,
    required this.macroResolver,
    required this.store,
    required this.review,
    required this.service,
    required this.journalMaintenance,
    required this.currentSessionId,
    required this.activeCharacter,
    required this.activeGroup,
    required this.groupCharacters,
    required this.sceneGuestCards,
    required this.characterIdFor,
    required this.memorySettings,
    required this.bbEnabledFor,
    required this.hasLlm,
    required this.isGrowthPassRunning,
    required this.awaitHistoryHydrated,
    required this.setPending,
    required this.notify,
  });

  final List<ChatMessage> messages;
  final MacroResolver macroResolver;
  final GrowthStore Function() store;
  final GrowthReview Function() review;
  final GrowthService Function() service;
  final JournalMaintenance Function() journalMaintenance;
  final String? Function() currentSessionId;
  final CharacterCard? Function() activeCharacter;
  final GroupChat? Function() activeGroup;
  final List<CharacterCard> Function() groupCharacters;
  final List<CharacterCard> Function() sceneGuestCards;
  final String Function(CharacterCard) characterIdFor;
  final MemorySettings Function() memorySettings;

  final bool Function(String ownerId) bbEnabledFor;

  final bool Function() hasLlm;
  final bool Function() isGrowthPassRunning;
  final Future<void> Function() awaitHistoryHydrated;

  final void Function(Map<String, dynamic>?) setPending;
  final void Function() notify;

  List<ChatMessage> get _messages => messages;
  MacroResolver get _macroResolver => macroResolver;
  GrowthStore get _growthStore => store();
  GrowthReview get _growthReview => review();
  GrowthService get _growthService => service();
  JournalMaintenance get _journalMaintenance => journalMaintenance();
  String? get _currentSessionId => currentSessionId();
  CharacterCard? get _activeCharacter => activeCharacter();
  GroupChat? get _activeGroup => activeGroup();
  List<CharacterCard> get _groupCharacters => groupCharacters();
  bool get _isGrowthPassRunning => isGrowthPassRunning();
  String _getCharacterIdFromCard(CharacterCard c) => characterIdFor(c);
  Future<void> _awaitHistoryHydrated() => awaitHistoryHydrated();

  GrowthReview get growthReview => _growthReview;

  List<GrowthRingData> growthRingsForOwner(String ownerId) =>
      _growthStore.allRingsFor(_currentSessionId, ownerId);

  int growthRingCountFor(CharacterCard card) => _growthStore
      .activeRingsFor(_currentSessionId, _getCharacterIdFromCard(card))
      .length;

  bool hasLegacyGrowthBlobFor(String ownerId) =>
      _growthStore.legacyBlobFor(_currentSessionId, ownerId) != null;

  Future<void> plantGrowthRingFor(
    String ownerId,
    String text, {
    String category = 'trait',
  }) async {
    final sessionId = _currentSessionId;
    if (sessionId == null || text.trim().isEmpty) return;
    final normalized = normalizeGrowthCategory(category);
    final isBogey = normalized == BoonsBogies.kCategoryBogey;
    await _growthStore.addRing(
      sessionId: sessionId,
      characterId: ownerId,
      content: text.trim(),
      category: normalized,
      strength: isBogey
          ? BoonsBogies.bogeyStrength(0)
          : GrowthPhysics.kDistillSeedStrength,
      pinned: true,
      metadata: isBogey ? BoonsBogies.bogeyMetadata() : null,
    );
    await refreshCache();
    notify();
  }

  Future<void> editGrowthRing(
    GrowthRingData ring, {
    required String text,
    String? category,
  }) async {
    if (text.trim().isEmpty) return;
    await _growthStore.reviseRing(
      ring,
      content: text.trim(),
      category: category == null ? null : normalizeGrowthCategory(category),
    );
    await refreshCache();
    notify();
  }

  Future<void> setBogeyLink(
    String ownerId,
    String ringId,
    String? boonRingId,
  ) async {
    final rings = growthRingsForOwner(ownerId);
    final bogey = rings.where((r) => r.id == ringId).firstOrNull;
    if (bogey == null || !BoonsBogies.isBogey(bogey)) return;
    if (boonRingId != null &&
        !rings.any(
          (r) => r.id == boonRingId && !r.retired && BoonsBogies.isBoon(r),
        )) {
      return;
    }
    await _growthStore.bogeys.setLink(bogey, boonRingId);
    await refreshCache();
    notify();
  }

  Future<void> setGrowthRingPinned(String ringId, bool pinned) async {
    await _growthStore.setPinned(ringId, pinned);
    await refreshCache();
    notify();
  }

  Future<void> retireGrowthRing(String ringId) async {
    if (await _proposeBogeyOvercome(ringId)) return;
    if (await _proposeBoonFaded(ringId)) return;
    await _growthStore.retireRing(ringId);
    await refreshCache();
    notify();
  }

  Future<void> unretireGrowthRing(GrowthRingData ring) async {
    await _growthStore.unretireRing(ring);
    await refreshCache();
    notify();
  }

  Future<void> deleteGrowthRing(String ringId, {required String caller}) async {
    if (await _proposeBogeyOvercome(ringId)) return;
    await _growthStore.deleteRing(ringId, caller: caller);
    await refreshCache();
    notify();
  }

  Future<bool> _proposeBogeyOvercome(String ringId) async {
    final sessionId = _currentSessionId;
    final db = _growthStore.getDb();
    if (sessionId == null || db == null) return false;
    final milestones = _growthReview.getMilestones();
    if (milestones == null) return false;
    final rows = await (db.select(
      db.growthRings,
    )..where((g) => g.sessionId.equals(sessionId))).get();
    for (final ring in rows) {
      if (ring.id != ringId || !BoonsBogies.isBogey(ring)) continue;
      await milestones.proposeOvercome(ring);
      notify();
      return true;
    }
    return false;
  }

  Future<bool> _proposeBoonFaded(String ringId) async {
    final sessionId = _currentSessionId;
    final db = _growthStore.getDb();
    final milestones = _growthReview.getMilestones();
    if (sessionId == null || db == null || milestones == null) return false;
    final rows = await (db.select(
      db.growthRings,
    )..where((g) => g.sessionId.equals(sessionId))).get();
    for (final ring in rows) {
      if (ring.id != ringId || !BoonsBogies.isBoon(ring)) continue;
      await GrowthBbExpiry.offer(
        milestones,
        ring,
        reason: GrowthBbExpiry.request,
      );
      notify();
      return true;
    }
    return false;
  }

  Future<void> resetGrowthFor(
    String ownerId, {
    String caller = 'growth-reset',
  }) async {
    final sessionId = _currentSessionId;
    if (sessionId == null) return;
    await _growthStore.deleteAllFor(sessionId, ownerId, caller: caller);
    await _growthStore.discardLegacyBlob(
      sessionId,
      ownerId,
      isGroup: _activeGroup != null,
    );
    await refreshCache();
    notify();
    debugPrint('[Growth] Reset for owner $ownerId');
  }

  Future<void> forceGrowthPass() async {
    await _awaitHistoryHydrated();
    await _growthService.runGrowthPass(force: true);
  }

  void requestSalienceKick({Map<String, dynamic>? onlyIf}) {
    if (onlyIf != null && !JournalPhysics.metadataIsSalient(onlyIf)) return;
    if (!_growthService.salienceKickGate.allow(
      sessionId: _currentSessionId,
      messageCount: _messages.length,
    )) {
      debugPrint(
        '[Journal] salient kick suppressed — within '
        '$kSalienceKickMinGapMessages messages of the last one',
      );
      return;
    }
    _journalMaintenance.eventKickPending = true;
    _growthService.eventKickPending = true;
  }

  void writePendingRealismMetadata(Map<String, dynamic>? value) {
    setPending(value);
    requestSalienceKick(onlyIf: value ?? const {});
  }

  void maybeRunGrowthPass() {
    if (!memorySettings().characterEvolutionEnabled) return;
    if (_isGrowthPassRunning) return;
    if (!hasLlm()) return;
    final sessionId = _currentSessionId;
    if (sessionId == null) return;

    unawaited(() async {
      await _awaitHistoryHydrated();
      if (!memorySettings().characterEvolutionEnabled) return;
      if (_isGrowthPassRunning) return;
      final sid = _currentSessionId;
      if (sid == null) return;
      final windowStart = _growthStore
          .cursorCachedFor(sid)
          .clamp(0, _messages.length);
      var userMessagesSincePass = 0;
      for (var i = windowStart; i < _messages.length; i++) {
        if (_messages[i].isUser) userMessagesSincePass++;
      }
      if (growthPassIsDue(
        userMessagesSincePass: userMessagesSincePass,
        interval: memorySettings().growthInterval,
        kickPending: _growthService.eventKickPending,
      )) {
        _growthService.runGrowthPass();
      }
    }());
  }

  Future<void> refreshCache() async {
    final sessionId = _currentSessionId;
    final epoch = _kits.bumpEpoch();
    if (sessionId == null) {
      _growthStore.invalidate();
      return;
    }
    final isGroup = _activeGroup != null;
    final ids = <String>[];
    final cast = <CharacterCard>[];
    String? activeId;
    if (isGroup) {
      for (final c in _groupCharacters) {
        cast.add(c);
        ids.add(_getCharacterIdFromCard(c));
      }
    } else {
      if (_activeCharacter != null) {
        cast.add(_activeCharacter!);
        activeId = _getCharacterIdFromCard(_activeCharacter!);
        ids.add(activeId);
      }
      for (final g in sceneGuestCards()) {
        cast.add(g);
        ids.add(_getCharacterIdFromCard(g));
      }
    }
    await _growthStore.refresh(
      sessionId,
      charIds: ids,
      activeCharId: activeId,
      isGroup: isGroup,
    );
    await _kits.settle(sessionId, cast, epoch);
  }

  late final GrowthKitSettler _kits = GrowthKitSettler(
    store: store,
    currentSessionId: currentSessionId,
    castCards: () => _activeGroup != null
        ? _groupCharacters
        : [?_activeCharacter, ...sceneGuestCards()],
    characterIdFor: characterIdFor,
    memorySettings: memorySettings,
    bbEnabledFor: bbEnabledFor,
    refreshCache: refreshCache,
    notify: notify,
  );

  KitOffer? get growthKitOffer => _kits.offer;

  bool get growthKitReplayAvailable => _kits.replayAvailable;
  Future<void> acceptGrowthKit() => _kits.accept();
  Future<void> declineGrowthKit() => _kits.decline();
  Future<void> offerGrowthKitAgain() => _kits.offerAgain();

  String effectivePersonality(
    CharacterCard card, {
    bool Function(String? sourceMessageIdsJson)? citationsVisible,
  }) => _growthService.effectivePersonality(
    card,
    citationsVisible: citationsVisible,
  );

  String resolvedCardPersonality(CharacterCard card, String userName) {
    return _macroResolver.resolve(
      _growthService.cardPersonality(card),
      MacroContext(userName: userName, characterName: card.name),
      section: 'persona',
    );
  }

  String resolvedGrowthBlock(
    CharacterCard card,
    String userName, {
    bool Function(String? sourceMessageIdsJson)? citationsVisible,
  }) {
    if (!_growthService.getGrowthEnabled()) return '';
    final raw = _growthService.growthBlockFor(
      card,
      citationsVisible: citationsVisible,
    );
    if (raw.isEmpty) return '';
    return _macroResolver.resolve(
      raw,
      MacroContext(userName: userName, characterName: card.name),
      section: 'persona',
    );
  }

  String effectiveScenario(CharacterCard card) => card.scenario;
}
