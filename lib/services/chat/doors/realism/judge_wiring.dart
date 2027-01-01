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
// Pre-gen judge builders: RealismEvals and ObjectiveProposal. The engine,
// the post-gen trio, the verifier and the dispatch are eval_wiring.dart;
// the tools transport is eval_transport.dart. objectivesActive stays the
// live AND.

import 'dart:async';

import 'package:drift/drift.dart' as drift;

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/inner_life.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/storage_service.dart';

extension RealismJudgeWiring on RealismGraph {
  RealismEvals buildEvals() {
    return RealismEvals(
      fireLLMEval: (p, {onChunk}) => transport.fireLLMEval(
        p,
        onChunk: onChunk,
        repeatPenalty: kScalarEvalRepeatPenalty,
        label: 'realism',
      ),
      fireTightEval: (prompt, {onChunk, wallClockTimeout}) async {
        var aborted = false;
        final raw = await transport.fireLLMEval(
          prompt,
          onChunk: onChunk,
          repeatPenalty: kScalarEvalRepeatPenalty,
          label: 'realism-fused',
          salvageReasoning: false,
          maxLength: kEvalRecoveryMaxLength,
          wallClockTimeout: wallClockTimeout,
          abortClientOnStop: true,
          onGuardAbort: () => aborted = true,
          stopWhen: (acc) =>
              usableEvalJsonText(
                stripEvalThinkBlocks(acc),
                tools: kOneShotEvalTools,
                toolChoice: kOneShotTool,
                callToText: (resp) =>
                    realismToolCallToJson(kOneShotTool, resp.calls),
              ) !=
              null,
        );
        return fusedTextFromRaw(raw, aborted: aborted);
      },
      fireToolEval: transport.fireToolEval,
      probe: transport.probe,
      getBackendIdentity: () => transport.backendIdentity,
      getPreferTextEvals: () => _storageService.realismSettings.preferTextEvals,
      isEvalCancelled: () =>
          evalStatus.cancelling ||
          evalStatus.cancelled ||
          _doors.turn().greetingEval.isStale(),
      stripThinkBlocks: stripEvalThinkBlocks,
      extractJsonInt: evalJsonInt,
      extractJsonBool: evalJsonBool,
      getActiveCharacter: () => session.activeCharacter,
      getActiveGroup: () => session.activeGroup,
      getIsObserverMode: () => _doors.entry().director.observerMode,
      getUserName: () => deps.services.personas.persona.name,
      getRealismEnabled: () => controls.realismEnabled,
      getObjectivesEnabled: () =>
          controls.objectivesActive &&
          !_doors.edits().reprocess.rescoringFeelings,
      getMessages: () => turnTranscript ?? session.messages,
      getPendingRealismMetadata: () => registers.pending ?? {},
      setPendingRealismMetadata: growthDesk.writePendingRealismMetadata,
      captureRealismState: snapshot.capture,
      getCharacterEmotion: () => registers.emotion,
      setCharacterEmotion: (v) => registers.emotion = v,
      getEmotionIntensity: () => registers.intensity,
      setEmotionIntensity: (v) => registers.intensity = v,
      getEmotionCause: () => registers.cause,
      setEmotionCause: (v) => registers.cause = v,
      getEmotionHeldTurns: () => registers.heldTurns,
      setEmotionHeldTurns: (v) => registers.heldTurns = v,
      beginMood: () {
        if (!mood.enabled || _doors.cast().baseline.isProcessingGreeting) {
          return null;
        }
        final sessionId = session.currentSessionId;
        final speaker = session.activeCharacter;
        final attempt = _doors.turn().progress.generationEpoch;
        final visible = turnTranscript ?? session.messages;
        final last = visible.lastOrNull;
        final owner = speaker == null ? null : session.characterIdFor(speaker);
        final recent = visible.reversed
            .take(16)
            .skipWhile((m) => !m.isUser)
            .where(
              (m) =>
                  !m.isUser &&
                  m.sender != 'System' &&
                  !m.isDream &&
                  (session.activeGroup == null && m.characterId == null ||
                      owner != null && m.characterId == owner),
            )
            .take(4)
            .map((m) {
              final stamp = m.activeMetadata?['realism_state'];
              return MoodState.fromStamp(
                stamp is Map ? stamp : null,
                MoodState.neutral,
              );
            })
            .toList();
        final scene = last != null && last.isUser ? last.displayText : '';
        var applied = false;
        return (previous, lead, text) {
          if (applied ||
              sessionId != session.currentSessionId ||
              !identical(speaker, session.activeCharacter) ||
              attempt != _doors.turn().progress.generationEpoch) {
            return;
          }
          applied = true;
          mood.accept(
            InnerLife.carrySource(previous, recent),
            lead,
            text,
            scene: scene,
          );
        };
      },
      noteSceneRead: (v) => controls.bogeys.noteSceneRead(v),
      relationshipService: relationship,
      nsfwService: nsfw,
      timeService: time,
      getExpressionEnabled: () =>
          _storageService.expressionSettings.expressionEnabled,
      getCharacterDossier: (card) => RealismPromptBuilder.characterDossier(
        name: card.name,
        personality: card.personality,
        description: card.description,
        growth: growthService.growthLinesFor(card),
      ),
      getPrimaryObjective: () => _doors.objectives().primaryObjective,
      getActiveObjectives: () => _doors.objectives().activeObjectives,
      getAmbitions: () =>
          session.activeCharacter == null ||
              !_storageService.realismSettings.ambitionsEnabled ||
              !controls.objectivesActive
          ? const []
          : ambitionsFor(session.activeCharacter!),
      getMutualOpening: mutualAfterglowOpening,
      getPcdActive: pcdActive,
      getPreferences: () {
        final ext = session.activeCharacter?.frontPorchExtensions;
        if (ext == null) return '';
        final adult = _storageService.realismSettings.adultThemesEnabled;
        return RealismPromptBuilder.preferencesBlock(
          charName: session.activeCharacter!.name,
          likes: ext.likes,
          dislikes: ext.dislikes,
          intimateInto: adult ? ext.intimateInto : const [],
          intimateNotInto: adult ? ext.intimateNotInto : const [],
          intimateAgency:
              _storageService.realismSettings.intimateAgencyEnabled &&
              controls.realismEnabled,
        );
      },
      getPlannerEnabled: () => _storageService.realismSettings.plannerEnabled,
      getRecentEndedObjectives: _doors.objectives().recentEndedLines,
      getObjectiveIgnoreTokens: _doors.objectives().objectiveIgnoreTokens,
      isSideQuestCooldownActive: () {
        final card = session.activeCharacter;
        return card != null &&
            sideQuestCooldownActive(
              session.messages,
              session.characterIdFor(card),
            );
      },
      getSideQuestCap: () => deps.services.maxSecondaryObjectives,
      setObjective:
          (
            text, {
            isPrimary = false,
            autoGenerateTasks = false,
            servedAmbition,
          }) => _doors.objectives().writer.setObjective(
            text,
            isPrimary: isPrimary,
            autoGenerateTasks: autoGenerateTasks,
            servedAmbition: servedAmbition,
            origin: kObjectiveOriginCharacter,
            recordTurnOps: true,
          ),
      verifyRealismOutput: verifier.verify,
    );
  }

  ObjectiveProposal buildObjectiveProposal() {
    final objectives = _doors.objectives();
    return ObjectiveProposal(
      stripThinkBlocks: stripEvalThinkBlocks,
      getLlmService: () => lanes.sideLane,
      getActiveCharacter: () => session.activeCharacter,
      ownerCard: objectives.ownerCard,
      getActiveGroup: () => session.activeGroup,
      getIsObserverMode: () => _doors.entry().director.observerMode,
      getUserName: () => deps.services.personas.persona.name,
      getRealismEnabled: () => controls.realismEnabled,
      getMessages: () => turnTranscript ?? session.messages,
      getActiveObjectives: () => objectives.activeObjectives,
      tasksForObjective: objectives.tasks.tasksFor,
      loadActiveObjectives: objectives.loadActiveObjectives,
      saveObjectiveTasks: (id, json) async {
        await deps.services.db().updateObjective(
          ObjectivesCompanion(id: drift.Value(id), tasks: drift.Value(json)),
        );
      },
      writeSyncedTasks: objectives.completion.writeSyncedTasks,
      retireObjective: objectives.completion.retireFromSync,
      setObjectiveDormant: objectives.completion.setDormant,
      isHeldToday: planner.isHeldTodayObjective,
      getIsCheckingCompletion: () => objectives.isCheckingCompletion,
      setIsCheckingCompletion: (v) {
        objectives.isCheckingCompletion = v;
        deps.notify();
      },
      onNotify: deps.notify,
      fireToolEval: transport.fireToolEval,
      probe: transport.probe,
      getBackendIdentity: () => transport.backendIdentity,
      getPreferTextEvals: () => _storageService.realismSettings.preferTextEvals,
      onObjectiveCompleted: () => growthDesk.requestSalienceKick(),
      onQuestAchieved: (obj) {
        if (planner.isHeldTodayObjective(obj)) {
          unawaited(planner.onTodayObjectiveCompleted(obj));
          return;
        }
        if (!_storageService.realismSettings.ambitionsEnabled) return;
        final sessionId = session.currentSessionId;
        if (sessionId == null) return;
        final card =
            session.groupCharacters
                .where((c) => session.characterIdFor(c) == obj.characterId)
                .firstOrNull ??
            (session.activeCharacter != null &&
                    session.characterIdFor(session.activeCharacter!) ==
                        obj.characterId
                ? session.activeCharacter
                : null);
        final ambitionList = card?.frontPorchExtensions?.ambitions ?? const [];
        if (card == null || ambitionList.isEmpty) return;
        unawaited(
          ambitions.onQuestAchieved(
            sessionId: sessionId,
            characterId: obj.characterId,
            characterName: card.name,
            objectiveText: obj.objective,
            ambitions: ambitionList,
            servedAmbition: obj.servedAmbition,
            storyDay: time.dayCount,
            storyClock: time.storyClockIso,
          ),
        );
      },
      onObjectiveStale: (obj) {
        if (!planner.isHeldTodayObjective(obj)) return;
        final today = _doors.sessions().today;
        final held = today.todaySentence ?? obj.objective;
        planner.recordTodayPointerOp();
        today.todayObjectiveId = null;
        today.todayObjectiveText = null;
        today.setTodaySentence(null);
        unawaited(() async {
          await planner.journalResolvedToday(
            held,
            fate: PlannerTodayFate.abandoned,
          );
          await planner.persistTodayObjectiveId(null);
        }());
      },
    );
  }
}

extension on RealismGraph {
  StorageService get _storageService => deps.services.storage;
  RealismDoors get _doors => deps.doors;
}
