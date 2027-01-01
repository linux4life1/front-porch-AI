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
//
// Prompt-injection leaf builders. The lore enumerator is chat_lore.dart and
// the places and weather are chat_places.dart. objectivesActive stays the
// live AND.

import 'package:front_porch_ai/database/database.dart' show Objective;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/prompt_injection.dart';
import 'package:front_porch_ai/services/storage_service.dart';

extension RealismInjectionWiring on RealismGraph {
  AuthorNoteBuilder buildAuthorNotes() {
    final objectives = deps.doors.objectives;
    return AuthorNoteBuilder(
      getActiveObjectives: () =>
          controls.objectivesActive ? objectives().activeObjectives : const [],
      getPrimaryObjective: () => objectives().primaryObjective,
      tasksForObjective: (o) => objectives().tasks.tasksFor(o),
      getSecondaryObjectives: () => objectives().secondaryObjectives,
      getStreakLine: () => controls.objectivesActive
          ? objectiveStreakLine(objectives().objectiveTally.recent)
          : null,
      isResting: (o) =>
          o is Objective &&
          objectiveFixated(
            messages: session.messages,
            questTexts: openQuestMentionTexts(
              o.objective,
              objectives().tasks.tasksFor(o),
            ),
            speakerId: session.activeGroup != null ? o.characterId : null,
            ignore: objectives().objectiveIgnoreTokens(),
          ),
    );
  }

  RelationshipInjection buildRelationshipInjection() {
    return RelationshipInjection(
      relationshipService: relationship,
      getRealismEnabled: () => controls.realismEnabled,
      getIsGroupNonObserverMode: () => session.activeGroup != null,
      getCurrentSpeakerIdForRealism: groups.currentSpeakerId,
      getGroupCharacters: () => session.groupCharacters,
      getActiveCharacter: () => session.activeCharacter,
      getShouldTrackInterCharacterRelationships: () =>
          deps.doors.entry().reads.shouldTrackInterCharacterRelationships,
      getGroupInt: (charId, key, {int defaultValue = 0}) =>
          groups.intOr(charId, key, defaultValue),
      getCharacterIdFromCard: session.characterIdFor,
      getInterCharacterRelationships:
          relationship.getInterCharacterRelationships,
      getMessages: () => turnTranscript ?? session.messages,
      getPendingMetadata: () => registers.pending,
    );
  }

  EmotionInjection buildEmotionInjection() {
    return EmotionInjection(
      getRealismEnabled: () => controls.realismEnabled,
      getCharacterEmotion: () => registers.emotion,
      getEmotionIntensity: () => registers.intensity,
      getEmotionCause: () => registers.cause,
      getEmotionHeldTurns: () => registers.heldTurns,
      innerCue: () => mood.enabled
          ? mood.inner
                .withoutLead(registers.emotion)
                .replyCue(group: session.activeGroup != null)
          : '',
    );
  }

  bool returningFromCutaway({ChatMessage? currentReply}) {
    final view = turnTranscript;
    if (view == null || session.activeGroup == null) return false;
    final id = groups.currentSpeakerId();
    for (final row in view.reversed) {
      if (identical(row, currentReply)) continue;
      if (!row.isUser && row.characterId == id) return row.isPrivateCutaway;
    }
    return false;
  }

  BehavioralInjection buildBehavioralInjection() {
    return BehavioralInjection(
      lastTurnWasPrivate: returningFromCutaway,
      relationshipService: relationship,
      getRealismEnabled: () => controls.realismEnabled,
      getOccupation: () => groups.workFieldsForCurrentSpeaker().occupation,
      getHours: () => groups.workFieldsForCurrentSpeaker().hours,
      getOccupationBrief: () =>
          groups.workFieldsForCurrentSpeaker().occupationBrief,
      getWorkDays: () => groups.workFieldsForCurrentSpeaker().workDays,
      getClockMinutes: () => time.clockMinutes,
      getWeekday: () => time.clock.weekday,
      getIsGroup: () => session.activeGroup != null,
      getHeldAway: () =>
          groups.members[groups.currentSpeakerId()]?.awayHeld ?? false,
    );
  }

  WeatherInjection buildWeatherInjection() {
    return WeatherInjection(
      getWeather: () => weather.currentSegmentWeather,
      getPreviousSegment: () => weather.previousSegmentWeather,
      getUpcoming: () => weather.upcomingWeather,
      suppressForeshadow: () => places.biomes.isSpanStart(time.dayCount),
      getBiome: () => weather.activeChatBiome,
    );
  }

  PlanInjection buildPlanInjection() {
    return PlanInjection(
      getTodayLine: () => deps.doors.sessions().today.todaySentence,
      getPlannerEnabled: () => _storageService.realismSettings.plannerEnabled,
      getClockMinutes: () => time.clockMinutes,
      getWeekday: () => time.clock.weekday,
      getActiveCharacter: () => session.activeCharacter,
      getIsGroupNonObserverMode: () => session.activeGroup != null,
      getCurrentSpeakerIdForRealism: groups.currentSpeakerId,
      getGroupCharacters: () => session.groupCharacters,
      getCharacterIdFromCard: session.characterIdFor,
      getHeldAway: () =>
          groups.members[groups.currentSpeakerId()]?.awayHeld ?? false,
      getOccupation: () => groups.workFieldsForCurrentSpeaker().occupation,
      getHours: () => groups.workFieldsForCurrentSpeaker().hours,
      getWorkDays: () => groups.workFieldsForCurrentSpeaker().workDays,
    );
  }

  AmbitionInjection buildAmbitionInjection() {
    return AmbitionInjection(
      ambitionService: ambitions,
      getSessionId: () => session.currentSessionId,
      getActiveCharacter: () => session.activeCharacter,
      getIsGroupNonObserverMode: () => session.activeGroup != null,
      getCurrentSpeakerIdForRealism: groups.currentSpeakerId,
      getGroupCharacters: () => session.groupCharacters,
      getCharacterIdFromCard: session.characterIdFor,
    );
  }

  PreferencesInjection buildPreferencesInjection() {
    return PreferencesInjection(
      getActiveCharacter: () => session.activeCharacter,
      getIsGroupNonObserverMode: () => session.activeGroup != null,
      getCurrentSpeakerIdForRealism: groups.currentSpeakerId,
      getGroupCharacters: () => session.groupCharacters,
      getCharacterIdFromCard: session.characterIdFor,
      getNsfwEnabled: () => _storageService.realismSettings.adultThemesEnabled,
      getIntimateAgencyEnabled: () =>
          _storageService.realismSettings.intimateAgencyEnabled &&
          controls.realismEnabled,
    );
  }

  InventoryInjection buildInventoryInjection() {
    return InventoryInjection(
      getActiveCharacter: () => session.activeCharacter,
      getIsGroupNonObserverMode: () => session.activeGroup != null,
      getCurrentSpeakerIdForRealism: groups.currentSpeakerId,
      getGroupCharacters: () => session.groupCharacters,
      getCharacterIdFromCard: session.characterIdFor,
      getPockets: (id) => pocketsLedger.pocketsFor(id),
      getCurrentDay: () => time.morningAnchoredDayCount,
      takePendingIntros: (charId) => pocketsLedger.takePendingIntros(charId),
      getUserName: () => deps.services.personas.persona.name,
    );
  }

  PromiseDebtInjection buildPromiseDebtInjection() {
    return PromiseDebtInjection(
      getCurrentStoryDay: () => controls.clockRunning ? time.dayCount : null,
      promiseDebtService: promiseDebt,
      getSessionId: () => session.currentSessionId,
      getActiveCharacter: () => session.activeCharacter,
      getIsGroupNonObserverMode: () => session.activeGroup != null,
      getCurrentSpeakerIdForRealism: groups.currentSpeakerId,
      getGroupCharacters: () => session.groupCharacters,
      getCharacterIdFromCard: session.characterIdFor,
      getUserName: () => deps.services.personas.persona.name,
    );
  }

  NsfwInjection buildNsfwInjection() {
    return NsfwInjection(
      nsfwService: nsfw,
      getRealismEnabled: () => controls.realismEnabled,
      getActiveCharacter: () => session.activeCharacter,
      getIsGroupNonObserverMode: () => session.activeGroup != null,
      getCurrentSpeakerIdForRealism: groups.currentSpeakerId,
      getGroupCharacters: () => session.groupCharacters,
      getCharacterIdFromCard: session.characterIdFor,
      getMutualOpening: mutualAfterglowOpening,
      getPcdActive: pcdActive,
      getIsDirectorMode: () =>
          deps.doors.entry().director.directing &&
          !deps.doors.cast().idle.autoResponseInProgress,
    );
  }

  bool pcdActive() {
    return pcdWindowActive(
      messages: session.messages,
      speakerId: session.activeGroup != null ? groups.currentSpeakerId() : null,
      isUser: (m) => m.isUser || _isGuestAuthored(m),
      climaxStamped: (m) => m.activeMetadata?['climax_triggered'] == true,
      pcdStamped: (m) => m.activeMetadata?['pcd'] == true,
      speakerOf: (m) {
        final card = speakerFor(m);
        return card == null ? null : session.characterIdFor(card);
      },
    );
  }

  bool mutualAfterglowOpening() {
    if (!nsfw.isOpeningAfterglowTurn) return false;
    final group = session.activeGroup != null;
    for (final m in session.messages.reversed) {
      if (m.isUser) continue;
      if (_isGuestAuthored(m)) continue;
      final meta = m.activeMetadata;
      if (meta?['climax_triggered'] != true) continue;
      if (group) {
        final card = speakerFor(m);
        if (card == null ||
            session.characterIdFor(card) != groups.currentSpeakerId()) {
          continue;
        }
      }
      return meta?['user_climaxed'] == true;
    }
    return false;
  }

  ChaosInjection buildChaosInjection() {
    return ChaosInjection(
      chaosModeService: chaos,
      getActiveCharacter: () => groups.workSpeakerCard(),
      getSpeakerBag: () {
        if (session.activeGroup == null) return null;
        final id = groups.currentSpeakerId();
        return id.isEmpty ? null : groups.members[id];
      },
    );
  }

  NeedsInjection buildNeedsInjection() {
    return NeedsInjection(
      needsSimulation: needs,
      getNeedsSimEnabled: () => needsPass.active,
      getRealismEnabled: () => controls.realismEnabled,
      getIsGroupNonObserverMode: () => session.activeGroup != null,
      getCurrentSpeakerIdForRealism: groups.currentSpeakerId,
      getGroupCharacters: () => session.groupCharacters,
      getEnjoysLowHygiene: () => controls.enjoysLowHygiene,
      getGroupNeeds: groups.needsOf,
      getCharacterIdFromCard: session.characterIdFor,
      getNeedsOff: () =>
          session.activeCharacter?.frontPorchExtensions?.needsOff ?? const [],
    );
  }

  RealismStateInjection buildRealismStateInjection() {
    final sessions = deps.doors.sessions;
    return RealismStateInjection(
      getStandingMood: () => standingMood.injection,
      getAmbitionsEnabled: () =>
          _storageService.realismSettings.ambitionsEnabled &&
          controls.objectivesActive,
      getPromisesEnabled: () =>
          _storageService.realismSettings.promiseLedgerEnabled &&
          _storageService.memorySettings.journalEnabled,
      relationshipInjection: relationshipInjection,
      emotionInjection: emotionInjection,
      timeInjection: timeInjection,
      weatherInjection: weatherInjection,
      ambitionInjection: ambitionInjection,
      planInjection: planInjection,
      preferencesInjection: preferencesInjection,
      inventoryInjection: inventoryInjection,
      promiseDebtInjection: promiseDebtInjection,
      behavioralInjection: behavioralInjection,
      nsfwInjection: nsfwInjection,
      needsInjection: needsInjection,
      getRealismEnabled: () => realismActiveThisMode,
      getOffStageLive: () =>
          deps.doors.entry().director.directing &&
          controls.realismEnabled &&
          !deps.doors.cast().idle.autoResponseInProgress,
      getClockRunningOverride: () => controls.clockRunning,
      getAbsenceNote: () {
        if (!_storageService.realismSettings.absenceAckEnabled ||
            !sessions().absenceAckPending) {
          return null;
        }
        final phrase = sessions().absencePhrase;
        return phrase == null ? null : AbsenceTracker.ackNote(phrase);
      },
      getIsGroupNonObserverMode: () => session.activeGroup != null,
      getCurrentSpeakerIdForRealism: groups.currentSpeakerId,
      getGroupCharacters: () => session.groupCharacters,
      getActiveCharacter: () => session.activeCharacter,
      getCharacterIdFromCard: session.characterIdFor,
    );
  }
}

extension on RealismGraph {
  StorageService get _storageService => deps.services.storage;
  bool _isGuestAuthored(ChatMessage m) =>
      deps.doors.cast().guests.isGuestAuthoredMessage(m);
}
