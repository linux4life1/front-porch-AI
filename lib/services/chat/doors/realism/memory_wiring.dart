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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/turn/speaker_history.dart';
import 'package:front_porch_ai/services/chat/growth_bb_expiry.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/prompt_injection.dart';
import 'package:front_porch_ai/services/storage_service.dart';

extension RealismMemoryWiring on RealismGraph {
  SpeakerHistory? _memorySpeakerHistory(CharacterCard owner) {
    if (session.activeGroup == null ||
        !_storageService.memorySettings.groupPresenceContextEnabled ||
        !session.groupCharacters.any((m) => session.characterIdFor(m) == session.characterIdFor(owner))) {
      return null;
    }
    return SpeakerHistory(
      member: groups.memberForWrite(session.characterIdFor(owner)),
      sessionId: session.currentSessionId ?? '',
      speakerId: session.characterIdFor(owner),
      messages: session.messages,
      visible: deps.doors.cast().memory.speakerVisibility(owner),
    );
  }

  JournalStore buildJournalStore() {
    return JournalStore(
      getDb: deps.services.db,
      embedText: (text) async => await deps.services.memory()?.embedText(text),
    );
  }

  PorchMemoryImportService buildPorchImport() {
    return PorchMemoryImportService(
      journalStore: journalStore,
      getFpaRootPath: () => _storageService.rootPath,
      isImportEnabled: () =>
          _storageService.memorySettings.importLlmertaPorchMemories,
      getMaxCards: () => _storageService.memorySettings.journalMaxCards,
      libraryStableGroupIds: () {
        final repo = deps.services.characters();
        if (repo == null) return <String>{};
        return {for (final c in repo.characters) session.characterIdFor(c)};
      },
      getConsumedBlockKeys: () =>
          _storageService.memorySettings.porchConsumedBlockKeys,
      setConsumedBlockKeys: (keys) =>
          _storageService.memorySettings.setPorchConsumedBlockKeys(keys),
    );
  }

  JournalReview buildJournalReview() {
    return JournalReview(
      store: journalStore,
      getSessionId: () => session.currentSessionId,
      setRecap: (t) => _sessions.summary = t,
      setCursor: (i) => _sessions.summaryLastIndex = i,
      onSaveChat: _saveChat,
      onNotify: deps.notify,
      getMaxCards: () => _storageService.memorySettings.journalMaxCards,
    );
  }

  JournalMaintenance buildJournalMaintenance() {
    return JournalMaintenance(
      store: journalStore,
      review: journalReview,
      probe: transport.probe,
      fireLLMEval: (p) => transport.fireLLMEval(p, label: 'journal'),
      fireToolEval: transport.fireToolEval,
      getPreferTextEvals: () => _storageService.realismSettings.preferTextEvals,
      getPassEpoch: () => deps.doors.turn().memoryPassEpoch,
      getReviewFirst: () => _storageService.memorySettings.journalReviewFirst,
      getBackendIdentity: () => transport.backendIdentity,
      stripThinkBlocks: stripEvalThinkBlocks,
      getSessionId: () => session.currentSessionId,
      getActiveCharacter: () => session.activeCharacter,
      getActiveGroup: () => session.activeGroup,
      getGroupCharacters: () => session.groupCharacters,
      getCharacterIdFromCard: session.characterIdFor,
      getMessages: () => session.messages,
      getUserName: () => deps.services.personas.persona.name,
      getSpeakerHistory: _memorySpeakerHistory,
      getCursor: () => _sessions.summaryLastIndex,
      setCursor: (i) => _sessions.summaryLastIndex = i,
      getRecap: () => _sessions.summary,
      setRecap: (t) => _sessions.summary = t,
      getIsPassRunning: () => _sessions.isSummaryGenerating,
      setIsPassRunning: (v) => _sessions.isSummaryGenerating = v,
      getMaxCards: () => _storageService.memorySettings.journalMaxCards,
      onNotify: deps.notify,
      onSaveChat: _saveChat,
      getCurrentStoryDay: () => time.dayCount,
      getCurrentStoryClockIso: () => time.storyClockIso,
    );
  }

  JournalInjection buildJournalInjection() {
    return JournalInjection(
      store: journalStore,
      getSessionId: () => session.currentSessionId,
      getMessageAt: (p) =>
          p >= 0 && p < session.messages.length ? session.messages[p] : null,
      getCurrentEmotion: () => controls.realismEnabled ? registers.emotion : '',
      getCurrentStoryDay: () => time.dayCount,
      getStoryStartDate: () => time.startDate,
    );
  }

  GrowthStore buildGrowthStore() {
    return GrowthStore(
        getDb: deps.services.db,
        resolveMacros: (charId, text) {
          String? name;
          if (session.activeCharacter != null &&
              session.characterIdFor(session.activeCharacter!) == charId) {
            name = session.activeCharacter!.name;
          }
          if (name == null) {
            for (final c in session.groupCharacters) {
              if (session.characterIdFor(c) == charId) {
                name = c.name;
                break;
              }
            }
          }
          if (name == null) {
            for (final g in _guestCards) {
              if (session.characterIdFor(g) == charId) {
                name = g.name;
                break;
              }
            }
          }
          return resolveGrowthMacros(
            text,
            charName: name,
            userName: deps.services.personas.persona.name,
          );
        },
      )
      ..bbCapHold = (ring) => GrowthBbExpiry.offer(
        growthMilestones,
        ring,
        reason: GrowthBbExpiry.request,
      );
  }

  GrowthReview buildGrowthReview() {
    return GrowthReview(
      store: growthStore,
      getSessionId: () => session.currentSessionId,
      getIsGroup: () => session.activeGroup != null,
      getBoonsBogiesEnabled: () =>
          _storageService.memorySettings.boonsBogiesEnabled,
      getMilestones: () => growthMilestones,
      onApplied: () async {
        await growthDesk.refreshCache();
        await milestoneSurface.check();
      },
      onNotify: deps.notify,
    );
  }

  GrowthService buildGrowthService() {
    return GrowthService(
      store: growthStore,
      review: growthReview,
      probe: transport.probe,
      fireLLMEval: (p) => transport.fireLLMEval(p, label: 'growth'),
      fireToolEval: transport.fireToolEval,
      getPreferTextEvals: () => _storageService.realismSettings.preferTextEvals,
      getPassEpoch: () => deps.doors.turn().memoryPassEpoch,
      stripThinkBlocks: stripEvalThinkBlocks,
      getBackendIdentity: () => transport.backendIdentity,
      getSessionId: () => session.currentSessionId,
      getActiveCharacter: () => session.activeCharacter,
      getActiveGroup: () => session.activeGroup,
      getGroupCharacters: () => session.groupCharacters,
      getSceneGuestCards: () => _guestCards,
      getCharacterIdFromCard: session.characterIdFor,
      getMessages: () => session.messages,
      getUserName: () => deps.services.personas.persona.name,
      getRecap: () => _sessions.summary,
      getJournalCards: (sessionId, charId) async => [
        for (final c in await journalStore.cardsFor(sessionId, charId))
          cooledForStoryDay(c, time.dayCount),
      ],
      getSpeakerHistory: _memorySpeakerHistory,
      getGrowthEnabled: () =>
          _storageService.memorySettings.characterEvolutionEnabled,
      getReviewFirst: () => _storageService.memorySettings.growthReviewFirst,
      getBoonsBogiesEnabled: () =>
          _storageService.memorySettings.boonsBogiesEnabled,
      getBbEnabledFor: (id) => controls.bbEnabledFor(id),
      getGrowthInterval: () => _storageService.memorySettings.growthInterval,
      getIsPassRunning: () => growthPassRunning,
      setIsPassRunning: (v) => growthPassRunning = v,
      refreshCache: () async {
        await growthDesk.refreshCache();
        await milestoneSurface.check();
      },
      onNotify: deps.notify,
    );
  }

  GrowthDesk buildGrowthDesk() => GrowthDesk(
    messages: session.messages,
    macroResolver: deps.services.macros,
    store: () => growthStore,
    review: () => growthReview,
    service: () => growthService,
    journalMaintenance: () => journalMaintenance,
    currentSessionId: () => session.currentSessionId,
    activeCharacter: () => session.activeCharacter,
    activeGroup: () => session.activeGroup,
    groupCharacters: () => session.groupCharacters,
    sceneGuestCards: () => _guestCards,
    characterIdFor: session.characterIdFor,
    memorySettings: () => _storageService.memorySettings,
    bbEnabledFor: (id) => controls.bbEnabledFor(id),
    hasLlm: () => deps.services.llmProvider() != null,
    isGrowthPassRunning: () => growthPassRunning,
    awaitHistoryHydrated: () => _sessions.window.awaitHistoryHydrated(),
    setPending: (v) => registers.pending = v,
    notify: deps.notify,
  );

  ItemCardJournal buildItemCards() => ItemCardJournal(
    messages: session.messages,
    history: _sessions.history,
    currentSessionId: () => session.currentSessionId,
    journalStore: () => journalStore,
    db: deps.services.db,
    time: () => time,
    memorySettings: () => _storageService.memorySettings,
    activeCharacterName: () => session.activeCharacter?.name,
  );

  TimelineInvalidator buildTimeline() => TimelineInvalidator(
    messages: session.messages,
    currentSessionId: () => session.currentSessionId,
    summary: () => _sessions.summary,
    setSummary: (v) => _sessions.summary = v,
    armRecapClear: () => _sessions.recapClearArmed = true,
    summaryLastIndex: () => _sessions.summaryLastIndex,
    setSummaryLastIndex: (v) => _sessions.summaryLastIndex = v,
    journalStore: () => journalStore,
    journalReview: () => journalReview,
    journalMaintenance: () => journalMaintenance,
    growthStore: () => growthStore,
    growthReview: () => growthReview,
    growth: () => growthDesk,
    itemCards: () => itemCards,
    invalidateMoments: (sessionId, position) async {
      milestoneSurface.forget(
        await growthMilestones.invalidatePendingFrom(sessionId, position),
      );
    },
    db: deps.services.db,
    disposed: () => deps.life.disposed,
    notify: deps.notify,
  );

  MilestoneFeed buildMilestoneFeed() => MilestoneFeed(
    getDb: deps.services.db,
    getMessages: () => session.messages,
  );

  AmbitionService buildAmbitions() {
    return AmbitionService(
      journalStore: journalStore,
      growthStore: growthStore,
      fireEval: (prompt) async {
        final raw = await llmEvalEngine.fireLLMEval(prompt, label: 'ambition');
        return raw == null ? null : llmEvalEngine.stripThinkBlocks(raw);
      },
      getMaxCards: () => _storageService.memorySettings.journalMaxCards,
      onWaypoint: () => growthDesk.requestSalienceKick(),
      onCacheWarmed: () {
        if (!deps.life.disposed) deps.notify();
      },
    );
  }

  List<({String text, int progress})> ambitionsFor(CharacterCard card) {
    final sessionId = session.currentSessionId;
    final list = card.frontPorchExtensions?.ambitions ?? const [];
    if (sessionId == null || list.isEmpty) return const [];
    final cid = session.characterIdFor(card);
    ambitions.ensureCacheWarm(sessionId, cid);
    final progress = ambitions.cachedProgress(sessionId, cid) ?? const {};
    return [for (final a in list) (text: a, progress: progress[a] ?? 0)];
  }

  PromiseDebtService buildPromiseDebt() {
    return PromiseDebtService(
      journalStore: journalStore,
      fireEval: (prompt) async {
        final raw = await llmEvalEngine.fireLLMEval(prompt, label: 'promise');
        return raw == null ? null : llmEvalEngine.stripThinkBlocks(raw);
      },
      getMaxCards: () => _storageService.memorySettings.journalMaxCards,
      applyDeltas: (sessionId, characterId, trustDelta, bondDelta) async {
        if (deps.life.disposed ||
            session.currentSessionId != sessionId ||
            !controls.realismEnabledFor(characterId)) {
          return;
        }

        void apply() {
          relationship.applyTrustDelta(trustDelta);
          relationship.applyScoreDelta(bondDelta);
        }

        if (session.activeGroup == null) {
          apply();
        } else {
          if (!session.groupCharacters.any(
            (card) => session.characterIdFor(card) == characterId,
          )) {
            return;
          }
          restores.keepingLiveSpeaker(() {
            groups.asSpeaker(characterId, () {
              dance.loadIntoScalars(characterId);
              apply();
              dance.saveScalarsIntoGroup(characterId);
            });
          });
        }
        await deps.doors.sessions().save();
      },
      onSalienceKick: () => growthDesk.requestSalienceKick(),
      onCacheWarmed: () {
        if (!deps.life.disposed) deps.notify();
      },
    );
  }

  DreamService buildDreams() {
    return DreamService(
      fireEval: (prompt) async {
        final raw = await llmEvalEngine.fireLLMEval(prompt, label: 'dream');
        return raw == null ? null : llmEvalEngine.stripThinkBlocks(raw);
      },
      isEnabled: () =>
          controls.clockRunning &&
          _storageService.memorySettings.journalEnabled &&
          _storageService.realismSettings.dreamsEnabled,
    );
  }
}

extension on RealismGraph {
  StorageService get _storageService => deps.services.storage;
  SessionStore get _sessions => deps.doors.sessions();
  List<CharacterCard> get _guestCards => deps.doors.cast().guests.state.cards;
  Future<void> _saveChat() => _sessions.save();
}
