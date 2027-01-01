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
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/chat/place_factory.dart';
import 'package:front_porch_ai/services/chat/scene/scene_backdrop.dart';
import 'package:front_porch_ai/services/expression_classifier.dart' show ExpressionClassifierService;
import 'package:front_porch_ai/services/chat_service.dart';

export 'kit_additions_api.dart';
export 'milestones_api.dart';

extension ChatServiceRealismLore on ChatService {
  List<LorebookEntry> getActiveGroupLoreEntries() => realism.lore.activeGroupLoreEntries();

  bool get groupLorebookUnreadable => realism.lore.groupLorebookUnreadable;

  List<LorebookEntry> get groupLorebookEntries => realism.lore.groupLorebookEntries;

  Lorebook get chatLorebook => realism.lore.timedEffects.chatLorebook;

  LorebookTimedEffects get loreTimedEffects => realism.lore.timedEffects;

  Set<LorebookEntry> previewLoreTriggers(String draft) => realism.lore.scanner.previewTriggers(draft);

  Set<LorebookEntry> currentlyActiveLoreEntries() => realism.lore.injector.activeEntries(sessionSeed: currentSessionId ?? '').toSet();
}

extension ChatServiceRealismPlaces on ChatService {
  List<String> get chatWorldIds => List.unmodifiable(realism.places.slots.allIds);

  String? get chatPrimaryWorldId => realism.places.slots.primaryId;

  List<String> get chatLoreWorldIds => List.unmodifiable(realism.places.slots.loreIds);

  Future<void> setChatWorldIds(List<String> worldIds) => realism.places.setChatWorldIds(worldIds);

  Future<void> setChatPlaceSlots({String? primaryId, List<String> loreIds = const []}) =>
      realism.places.setChatPlaceSlots(primaryId: primaryId, loreIds: loreIds);

  Future<void> setChatClimate(Biome biome) => realism.places.setChatClimate(biome);

  void flagSuggestedPlaceMove(String id) => realism.places.flagSuggestedPlaceMove(id);

  PendingPlaceMove? get pendingPlaceMove => realism.places.sceneMoves.pending;

  Future<void> acceptPlaceMove() => realism.places.acceptPlaceMove();

  void declinePlaceMove() => realism.places.declinePlaceMove();

  ProposedPlace? get pendingPlaceMint => realism.places.sceneMoves.mints.pending;

  void flagSuggestedPlaceMint(String name, String descriptor) => realism.places.flagSuggestedPlaceMint(name, descriptor);

  Future<PlaceMintResult> acceptMintedPlace({required bool alsoMove}) => realism.places.acceptMintedPlace(alsoMove: alsoMove);

  void ignoreMintedPlace() => realism.places.ignoreMintedPlace();

  SegmentWeather? get previousSegmentWeather {
    final now = currentSegmentWeather;
    return now == null ? null : realism.weather.previousSegmentBefore(now);
  }
}

extension ChatServiceRealismTools on ChatService {
  ToolCallSupport get toolCallSupport => realism.transport.toolCallSupport;
  bool get isTestingToolSupport => realism.transport.isTestingToolSupport;

  Future<void> testToolCalling() => realism.transport.testToolCalling();

  bool get toolCallingPaused => realism.transport.toolCallingPaused;

  Map<String, dynamic> get toolSupportJson => realism.transport.toolSupportJson;
}

extension ChatServiceRealismSeeds on ChatService {
  Map<String, dynamic> getBaselineSeedForGroupCharacter(CharacterCard character) => realism.restores.baselineSeedFor(character);
}

extension ChatServiceRealismLiving on ChatService {
  int get storyDayCount => realism.time.morningAnchoredDayCount;

  SceneBackdrop? get sceneBackdrop {
    final primaryId = realism.places.slots.primaryId;
    if (primaryId == null) return null;
    return sceneBackdropOf(realism.deps.services.worlds.chainFor(primaryId));
  }

  String? get chatSettingWorldName {
    final primaryId = realism.places.slots.primaryId;
    if (primaryId == null) return null;
    return realism.deps.services.worlds.chainFor(primaryId).lastOrNull?.name.trim();
  }
}

extension ChatServiceRealismDoors on ChatService {
  @visibleForTesting
  void debugPinTurnSpeakerForRealism(String? charId) {
    realism.groups.turnSpeakerId = charId;
  }

  @visibleForTesting
  void debugSetGroupWithUser(String charId, bool? v) {
    realism.groups.memberForWrite(charId).withUser = v;
  }

  @visibleForTesting
  String debugBuildPositionInjection() => realism.behavioralInjection.buildPositionInjection();

  @visibleForTesting
  void debugReloadFirstGroupSpeakerScalars() {
    if (groupCharacters.isEmpty) return;
    realism.dance.loadIntoScalars(characterIdFor(groupCharacters.first));
  }

  @visibleForTesting
  String debugGroupSlotEmotion(String charId) => realism.groups.members[charId]?.emotion ?? '';

  @visibleForTesting
  Map<String, int> debugGroupNeeds(String charId) => realism.groups.needsOf(charId);

  @visibleForTesting
  void debugSeedGroupSpeakerState(String charId, {Map<String, int>? needs, int? longTermTier, String? emotion, int? arousal, Refractory? refractory}) {
    final groups = realism.groups;
    if (needs != null) groups.setNeeds(charId, needs);
    if (longTermTier != null) {
      groups.memberForWrite(charId).longTermTier = longTermTier;
    }
    if (emotion != null) groups.memberForWrite(charId).emotion = emotion;
    if (arousal != null) groups.memberForWrite(charId).arousal = arousal;
    if (refractory != null) {
      groups.memberForWrite(charId).refractory = refractory;
    }
  }
}

extension ChatServiceMemoryDoors on ChatService {
  bool pocketsEnabledFor(String characterId) => pocketsFeatureEnabled && realism.pocketsLedger.pocketsEnabledFor(characterId);

  Future<void> addPocketItem(String characterId, {required PocketSection section, required String name, bool gift = false, bool correction = false}) async {
    if (!pocketsEnabledFor(characterId)) return;
    return realism.pocketsLedger.addPocketItem(characterId, section: section, name: name, gift: gift, correction: correction);
  }

  Future<void> removePocketItem(String characterId, {required PocketSection section, required int index}) async {
    if (pocketsFor(characterId) == null) return;
    return realism.pocketsLedger.removePocketItem(characterId, section: section, index: index);
  }

  void setPocketsFor(String characterId, Pockets p) => realism.pocketsLedger.setPocketsFor(characterId, p);

  Pockets startingPocketsFor(CharacterCard c) => PocketsLedger.startingPocketsFor(c);

  void seedPocketsFromCards() {
    if (!pocketsFeatureEnabled) return;
    realism.pocketsLedger.seedPocketsFromCards();
  }

  GrowthReview get growthReview => realism.growthDesk.growthReview;

  List<GrowthRingData> growthRingsForOwner(String ownerId) => realism.growthDesk.growthRingsForOwner(ownerId);

  /// Navigation only. Growth uses sourceMessageIds for reinforcement and
  /// invalidation, so replacing a fired swipe must never erase its trait.
  List<int> growthReceiptPositions(GrowthRingData ring) {
    if (!BoonsBogies.isBogey(ring)) return GrowthStore.receiptsOf(ring);
    final id = BoonsBogies.receiptIdOf(ring);
    final transcript = realism.growthDesk.messages;
    final base = historyBasePosition;
    return GrowthStore.mergedReceipts(ring, [
      for (var i = 0; i < transcript.length; i++)
        if (transcript[i].activeMetadata?[BoonsBogies.kBogeyReceipt] == id) base + i,
    ]);
  }

  int growthRingCountFor(CharacterCard card) => realism.growthDesk.growthRingCountFor(card);

  bool hasLegacyGrowthBlobFor(String ownerId) => realism.growthDesk.hasLegacyGrowthBlobFor(ownerId);

  Future<void> plantGrowthRingFor(String ownerId, String text, {String category = 'trait'}) =>
      realism.growthDesk.plantGrowthRingFor(ownerId, text, category: category);

  KitOffer? get growthKitOffer => realism.growthDesk.growthKitOffer;

  Future<void> acceptGrowthKit() => realism.growthDesk.acceptGrowthKit();

  Future<void> declineGrowthKit() => realism.growthDesk.declineGrowthKit();

  Future<void> offerGrowthKitAgain() => realism.growthDesk.offerGrowthKitAgain();

  bool get growthKitReplayAvailable => realism.growthDesk.growthKitReplayAvailable;

  Future<void> editGrowthRing(GrowthRingData ring, {required String text, String? category}) =>
      realism.growthDesk.editGrowthRing(ring, text: text, category: category);

  Future<void> setGrowthRingPinned(String ringId, bool pinned) => realism.growthDesk.setGrowthRingPinned(ringId, pinned);

  Future<void> retireGrowthRing(String ringId) => realism.growthDesk.retireGrowthRing(ringId);

  Future<void> unretireGrowthRing(GrowthRingData ring) => realism.growthDesk.unretireGrowthRing(ring);

  Future<void> deleteGrowthRing(String ringId, {required String caller}) => realism.growthDesk.deleteGrowthRing(ringId, caller: caller);

  Future<void> resetGrowthFor(String ownerId, {required String caller}) => realism.growthDesk.resetGrowthFor(ownerId, caller: caller);

  Future<void> forceGrowthPass() => realism.growthDesk.forceGrowthPass();
}

extension ChatServiceRealismReads on ChatService {
  ExpressionService get expressionService => realism.expression;
  int get chaosPressure => realism.chaos.chaosPressure;
  String get activeFixation => realism.relationship.activeFixation;
  bool get pendingTrustRepair => realism.relationship.pendingTrustRepair;

  String? get currentExpressionLabel => realism.expression.currentExpressionLabel;

  void setExpressionClassifierService(ExpressionClassifierService service) => realism.expression.setExpressionClassifierService(service);
  AvatarImage? resolveExpressionAvatar(CharacterCard character, {bool rerollIfSame = false}) =>
      realism.expression.resolveExpressionAvatarFor(character, labelOf: () => expressionLabelFor(character), rerollIfSame: rerollIfSame);

  bool get isCancellingRealismEval => realism.evalStatus.cancelling;

  String get moodLabel {
    final emotion = realism.registers.emotion;
    if (emotion.isEmpty) return 'Neutral';
    final capEmotion = emotion.substring(0, 1).toUpperCase() + emotion.substring(1);
    final intensity = realism.registers.intensity.isNotEmpty ? ' (${realism.registers.intensity})' : '';
    return '$capEmotion$intensity';
  }

  @visibleForTesting
  void debugArmPorchNightForTest({required String diaryCharacterId, required String injectionText}) {
    realism.porchImport.ackState.arm(diaryCharacterId: diaryCharacterId, injectionText: injectionText, journalCardIds: const []);
  }
}

extension RealismPresenceReads on RealismGraph {
  PresenceWhere presenceWhereForMember(CharacterCard member) {
    final work = groups.workFieldsFor(member);
    final state = groups.members[session.characterIdFor(member)];
    return derivePresence(
      occupation: work.occupation,
      hours: work.hours,
      clockMinutes: time.clockMinutes,
      weekday: time.clock.weekday,
      workDays: work.workDays,
      heldAway: state?.awayHeld ?? false,
      inScene: inSceneForPresence(stance: state?.spatialStance ?? '', withUser: state?.withUser),
    );
  }
}
