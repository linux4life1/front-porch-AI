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
import 'package:front_porch_ai/services/chat/inner_life_days.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/today_sentence.dart';
import 'package:front_porch_ai/services/storage_service.dart';

extension RealismCoreWiring on RealismGraph {
  TimeService buildTime() {
    return TimeService(
      onNotify: notifyListeners,
      onSaveChat: _saveChat,
      fireToolEval: transport.fireToolEval,
      probe: transport.probe,
      getBackendIdentity: () => transport.backendIdentity,
      onSetPendingRealismMetadata: (key, value) {
        registers.pending ??= {};
        registers.pending![key] = value;
        growthDesk.requestSalienceKick(onlyIf: registers.pending);
      },
      onStoryDayChanged: () {
        planner.recordTodayPointerOp();
        final held = _today.todaySentence;
        _today.setTodaySentence(null);
        return () async {
          await planner.journalResolvedToday(
            held,
            fate: PlannerTodayFate.dayAte,
          );
          await planner.deactivateTodayObjective();
        }();
      },
      onStoryDaysCrossed: (days, {manual = false}) {
        final tip = manual ? clockReader.visibleTipMessage() : null;
        final event = tip == null ? null : InnerLifeDays(scope);
        mood.easeForDays(days);
        mood.easeMembersForDays(days);
        if (tip != null) event!.record(tip, manualDays: days);
        if (manual) mood.patchLatestReplyStamps();
      },
      getPorchLifePassageOfTime: () =>
          _storageService.realismSettings.passageOfTimeDefault,
      getPlannerEnabled: () => _storageService.realismSettings.plannerEnabled,
      getScenePlaceOffer: () => buildScenePlaceOffer(
        enabled: _storageService.realismSettings.sceneSuggestionsEnabled,
        primaryId: places.primaryId,
        repo: deps.services.worlds,
        isDeclined: places.sceneMoves.isDeclined,
        attachedWorldIds: places.slots.allIds,
      ),
      onScenePlace: (id) {
        debugPrint('[Realism:Scene] suggested move pending: $id');
        places.flagSuggestedPlaceMove(id);
      },
      onNewPlace: (name, descriptor) {
        if (places.sceneMoves.mints.isIgnored(name)) {
          debugPrint('[Realism:Mint] "$name" is ignored in this chat');
          return;
        }
        places.flagSuggestedPlaceMint(name, descriptor);
      },
      onTodayEval: (line) {
        planner.recordTodayPointerOp();
        if (line.isEmpty) {
          _today.abandonToday();
          return Future<void>.value();
        }
        final prev = _today.todaySentence;
        _today.setTodaySentence(line);
        return () async {
          if (prev != null && prev != line) {
            await planner.journalResolvedToday(
              prev,
              fate: PlannerTodayFate.done,
            );
          }
          await planner.upsertTodayObjective(line);
        }();
      },
      onPatchLastMessageRealismState: (_, _, _) {},
    );
  }

  StoryClockScope buildClockScope() => StoryClockScope(
    session: session,
    history: _doors.sessions().history,
    time: () => time,
    clockRunning: () => controls.clockRunning,
  );

  StoryClockWriter buildClockWriter() => StoryClockWriter(
    clockScope,
    clockReader,
    currentSessionId: () => session.currentSessionId,
    saveChat: _saveChat,
    notify: notifyListeners,
    setGuestStatus: (status) => _doors.cast().guests.setStatus(status),
  );

  EpisodeCrumbMinter buildEpisodeCrumbs() => EpisodeCrumbMinter(
    clockRunning: () => controls.clockRunning,
    memorySettings: () => _storageService.memorySettings,
    currentSessionId: () => session.currentSessionId,
    cast: clockCast,
    time: () => time,
    history: _doors.sessions().history,
    messageCount: () => session.messages.length,
    workFieldsFor: workFieldsFor,
    characterIdFor: session.characterIdFor,
    journalStore: () => journalStore,
    heldAwayFor: (card) =>
        groups.members[session.characterIdFor(card)]?.awayHeld ?? false,
  );

  BirthdaySync buildBirthdays() => BirthdaySync(
    currentSessionId: () => session.currentSessionId,
    memorySettings: () => _storageService.memorySettings,
    time: () => time,
    persona: () => deps.services.personas.persona,
    cast: clockCast,
    characterIdFor: session.characterIdFor,
    journalStore: () => journalStore,
    objectivesActive: () => controls.objectivesActive,
    db: deps.services.db,
    reloadActiveObjectives: () => _doors.objectives().loadActiveObjectives(),
    maxSecondaryObjectives: deps.services.maxSecondaryObjectives,
  );

  GroupRealismStore buildGroups() => GroupRealismStore(
    isGroup: () => session.activeGroup != null,
    groupCharacters: () => session.groupCharacters,
    characterIdFor: session.characterIdFor,
    hostId: session.ragCharacterId,
    activeCharacter: () => session.activeCharacter,
    isGenerating: () => _doors.turn().progress.isGenerating,
    nextCharacter: () => _doors.entry().director.nextCharacter,
    workFieldsFor: workFieldsFor,
    chatRealism: () => controls.chatRealism,
    chatNeeds: () => controls.needsSimEnabled,
    chatObjectives: () => controls.objectivesEnabled,
    chatBb: () => controls.bbChatSwitch,
  );

  WorkFields workFieldsFor(CharacterCard card) => workFieldsForMember(
    card,
    deps.services.characters()?.characters ?? const <CharacterCard>[],
  );

  RealismScope buildScope() => RealismScope.of(
    session: session,
    turnTranscript: () => turnTranscript,
    observerMode: () => _doors.entry().director.observerMode,
    realismEnabled: () => controls.realismEnabled,
    realismEnabledFor: (id) => controls.realismEnabledFor(id),
    needsSimEnabled: () => controls.needsSimEnabled,
    realismSettings: () => _storageService.realismSettings,
    clockRunning: () => controls.clockRunning,
    characterIdFor: session.characterIdFor,
    groups: groups,
    needs: () => needs,
    relationship: () => relationship,
    nsfw: () => nsfw,
    time: () => time,
    pending: () => registers.pending,
    setPending: (v) => registers.pending = v,
    emotion: () => registers.emotion,
    setEmotion: (v) => registers.emotion = v,
    intensity: () => registers.intensity,
    setIntensity: (v) => registers.intensity = v,
    cause: () => registers.cause,
    setCause: (v) => registers.cause = v,
    heldTurns: () => registers.heldTurns,
    setHeldTurns: (v) => registers.heldTurns = v,
    saveChat: _saveChat,
    notify: notifyListeners,
  );

  NeedsPass buildNeedsPass() => NeedsPass(
    scope,
    loadIntoScalars: (id) => dance.loadIntoScalars(id),
    chatRealism: () => _realismChatSwitch,
    awayCareEnabled: () => _storageService.memorySettings.groupPresenceContextEnabled,
  );

  NeedsRewinds buildNeedsRewinds() => NeedsRewinds(
    scope,
    restoreRefractoryAfterBeat: (msg, id) =>
        afterglow.restoreAfterBeat(msg, id),
  );

  StandingMood buildStandingMood() => StandingMood(
    scope,
    weather: () => weather.currentWeather,
    needsActive: () => needsPass.active,
  );

  MoodRegisters buildMood() => MoodRegisters(
    scope,
    isTurnBusy: () =>
        _doors.turn().isTurnBusy || _doors.objectives().inObjectiveTurn,
  );

  RealismSnapshot buildSnapshot() => RealismSnapshot(
    scope,
    needsActive: () => needsPass.active,
    pocketsFor: (id) => pocketsLedger.pocketsFor(id),
    wearBeatOn: (msg) => needsPass.wearBeatOn(msg),
  );

  ChaosModeService buildChaos() {
    return ChaosModeService(
      onNotify: notifyListeners,
      onSaveChat: _saveChat,
      onSetPendingRealismMetadata: (key, value) {
        registers.pending ??= {};
        registers.pending![key] = value;
        growthDesk.requestSalienceKick(onlyIf: registers.pending);
      },
      isAdultAllowed: () => _storageService.realismSettings.adultThemesEnabled,
      getFrequency: () => _storageService.realismSettings.chaosFrequency,
      isHardLockActive: () => controls.chance.speakerHardLocked,
    );
  }

  NsfwService buildNsfw() {
    return NsfwService(
      getGroupInt: (charId, key, {int defaultValue = 0}) =>
          groups.intOr(charId, key, defaultValue),
      getGroupValue: (charId, key) => groups.members[charId]?.valueFor(key),
      setGroupValue: (charId, key, v) =>
          groups.memberForWrite(charId).setValue(key, v),
      isClockRunning: () => controls.clockRunning,
      afterglowOn: () =>
          _storageService.realismSettings.afterglowEnabled &&
          controls.afterglowSwitchForLoaded,
      chatSwitchOn: () => controls.afterglowSwitchForLoaded,
      heatOn: () => _storageService.realismSettings.heatEnabled,
    );
  }

  NeedsSimulation buildNeeds() {
    return NeedsSimulation(
      onNotify: notifyListeners,
      onSaveChat: _saveChat,
      getTimeOfDay: () => time.timeOfDay,
      getRealismEnabled: () => controls.realismEnabled,
      getObserverMode: () => _doors.entry().director.observerMode,
      getCurrentSpeakerIdForRealism: groups.currentSpeakerId,
      getIsGroupNonObserverMode: () => session.activeGroup != null,
      getGroupNeeds: groups.needsOf,
      setGroupNeeds: groups.setNeeds,
      getEnjoysLowHygiene: () => controls.enjoysLowHygiene,
      getNeedsSimEnabled: () => needsPass.active,
    );
  }

  ExpressionService buildExpression() {
    return ExpressionService(
      onNotify: notifyListeners,
      onSaveChat: _saveChat,
      fireToolEval: transport.fireToolEval,
      probe: transport.probe,
      getBackendIdentity: () => transport.backendIdentity,
      getIsEvaluatingRealism: () => evalStatus.evaluating,
      getStorageService: () => _storageService,
      getLlmServiceForReclass: () => lanes.sideLane,
      getIsGenerating: () => _doors.turn().progress.isGenerating,
      getCharacterEmotion: () => registers.emotion,
      getMessages: () => turnTranscript ?? session.messages,
      getIsThinkingModelForReclass: () {
        final llmP = deps.services.llmProvider();
        if (llmP != null && llmP.isLocal) {
          return _storageService.backendSettings.koboldThinkingModel;
        }
        if (llmP != null) {
          return _storageService.backendSettings.reasoningEnabled;
        }
        return false;
      },
      getRealismEvalCancelled: () => evalStatus.cancelled,
      setRealismEvalCancelled: (on) => evalStatus.cancelled = on,
      setIsEvaluatingRealism: (v) => evalStatus.evaluating = v,
      onHandleRealismEvalCancelledDuringOnnx: () async {
        _doors.cast().guests.setStatus('Realism classification interrupted.');
        evalStatus.cancelled = false;
        evalStatus.evaluating = false;
        notifyListeners();
      },
    );
  }
}

extension on RealismGraph {
  StorageService get _storageService => deps.services.storage;
  RealismDoors get _doors => deps.doors;
  TodaySentence get _today => _doors.sessions().today;

  bool get _realismChatSwitch => controls.chatRealism;

  void notifyListeners() => deps.notify();
  Future<void> _saveChat() => _doors.sessions().save();
}
