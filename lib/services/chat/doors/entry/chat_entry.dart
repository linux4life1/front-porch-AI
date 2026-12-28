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

import 'package:front_porch_ai/services/chat/scenario_opening.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/v2_card_service.dart';

import 'entry_door.dart';

class ChatEntry {
  ChatEntry(this._door, this._d);

  final EntryDoor _door;
  final EntryDeps _d;

  ChatSessionState get _session => _d.session;
  EntryServices get _s => _d.services;
  SessionStore get _store => _d.sessions();
  GroupSessionConfig get _group => _store.groupConfig;
  RealismScope get _scope => _s.realism();
  CastDoor get _cast => _s.cast();
  SceneGuestState get _sceneGuest => _cast.guests.state;
  GroupRealismStore get _groupStore => _scope.groups;
  RelationshipService get _relationshipService => _scope.relationship();
  NsfwService get _nsfwService => _scope.nsfw();
  TimeService get _timeService => _scope.time();
  NeedsSimulation get _needsSimulation => _scope.needs();
  ChaosModeService get _chaosModeService => _s.chaos();
  LorebookScanner get _lorebookScanner => _s.lorebook();
  ExpressionService get _expressionService => _s.expression();
  MoodRegisters get _mood => _s.mood();
  StoryClockWriter get _clockWriter => _s.clockWriter();
  GrowthDesk get _growthDesk => _s.growthDesk();

  bool get _realismChatSwitch => _s.controls().chatRealism;
  set _realismChatSwitch(bool on) => _s.controls().setChatRealism(on);
  set _bbChatSwitch(bool on) => _s.controls().setChatBb(on);

  bool get _needsSimEnabled => _scope.needsSimEnabled();
  set _needsSimEnabled(bool on) => _s.controls().needsSimEnabled = on;
  set _enjoysLowHygiene(bool on) => _s.controls().chatEnjoysLowHygiene = on;
  set _objectivesEnabled(bool on) => _s.controls().objectivesEnabled = on;
  set _isGrowthPassRunning(bool on) => _s.graph().growthPassRunning = on;
  set _pockets(Pockets? record) => _s.graph().hostPockets = record;

  Future<void> setActiveCharacter(CharacterCard? character) async {
    final ownedLoad = !_store.isLoadingSession;
    _door.cover.beginSessionLoad();
    try {
      await _s.turn().stops.cancelAndWaitForGeneration();
      await _door.cover.waitForTurnToSettle();
      _s.turn().progress.generationEpoch++;

      final sameCharacter =
          character != null &&
          _session.activeCharacter != null &&
          ((character.dbId != null && _session.activeCharacter!.dbId != null && character.dbId == _session.activeCharacter!.dbId) ||
              (character.name == _session.activeCharacter!.name && (character.dbId == null || _session.activeCharacter!.dbId == null)));
      if (sameCharacter && _session.messages.isNotEmpty) {
        if (character.dbId != null) {
          _session.activeCharacter = character;
        }
        _d.notify();
        return;
      }

      await _store.save();
      _session.currentSessionId = null;

      _cast.idle.cancelIdleTimer();
      _cast.idle.hasCompletedExchange = false;
      _cast.away.state.reset();

      _store.authorNote = '';
      _store.authorNoteStrength = 4;
      _store.authorNoteEnabled = true;
      _session.groupManager?.leaveGroup();
      _session.groupManager = null;
      _groupStore.members = {};
      _group.authorNotes = {};
      _group.authorNoteStrengths = {};
      _group.characterSystemPrompts = {};
      _group.ragEnabled = true;
      _group.retrievalCount = 4;
      _group.memoryBudgetPercent = 10.0;
      _group.characterRAGPriorities = {};

      _sceneGuest.ids.clear();
      _sceneGuest.cards.clear();
      _sceneGuest.pendingDeparture = null;
      _sceneGuest.nextQueuedSpeakerId = null;
      _sceneGuest.pendingPickerFilter = null;
      _cast.guests.resetActivityState();
      _sceneGuest.turnsSinceCastScan = 0;
      _sceneGuest.pendingDetection = null;
      _sceneGuest.offeredOrIgnoredNames.clear();
      _s.sceneMoves.reset(); // Slice 6: stale offers die with the session too.

      _session.activeCharacter = character;

      if (_s.storage.backendSettings.autostartOnChatOpen) {
        _s.llmProvider()?.ensureManagedBackendIsRunning();
      }

      if (_session.activeCharacter != null && _session.activeCharacter!.frontPorchExtensions == null && _session.activeCharacter!.imagePath != null) {
        try {
          final v2Service = V2CardService();
          final reloaded = await v2Service.readCard(_session.activeCharacter!.imagePath!);
          if (reloaded != null && reloaded.frontPorchExtensions != null) {
            _session.activeCharacter!.frontPorchExtensions = reloaded.frontPorchExtensions;
            _session.activeCharacter!.rawExtensions = reloaded.rawExtensions;
            debugPrint('[Chat] Reloaded frontPorchExtensions from PNG for ${_session.activeCharacter!.name}');
          }
        } catch (e) {
          debugPrint('[Chat] Failed to reload PNG extensions: $e');
        }
      }

      debugPrint(
        '[Chat] 🟡 setActiveCharacter: clearing messages '
        '(had ${_session.messages.length}) for ${character?.name}, loading session...',
      );
      await _cast.greetings.invalidateGreetingEval();
      _session.messages.clear();
      _cast.greetings.greetingIndex = 0;
      _store.history.reset();
      _session.currentSessionId = null;
      _store.today.clearTodayPointer();
      _store.summary = '';
      _store.summaryLastIndex = 0;
      _store.selectedLooks.clear(); // fresh 1:1: drop prior chat's per-chat look selection (keep reset blocks in sync)
      _store.summaryPaused =
          false; // explicit secondary zero for _summaryPaused (symmetric to _isSummaryGenerating; incomplete zeroing... now complete (see CLAUDE.md); see keep-sync + journal_maintenance)
      _store.isSummaryGenerating =
          false; // explicit secondary zero on setActiveCharacter (incomplete zeroing of secondary config on ... now complete; see keep-sync + journal_maintenance)
      _store.parentSessionId = null;
      _store.forkIndex = null;

      if (_session.activeCharacter != null) {
        _lorebookScanner.resetLorebookTriggerState();

        final prevArousal = _nsfwService.arousalLevel;
        final prevFixation = _relationshipService.activeFixation;
        final prevFixationLife = _relationshipService.fixationLifespan;
        _needsSimEnabled = false;
        _enjoysLowHygiene = false;
        _needsSimulation.clearVector();
        _needsSimulation.resetBuffers();
        _pockets = null;
        _s.controls().setChatPockets(_session.activeCharacter?.frontPorchExtensions?.pocketsEnabled ?? true);
        _realismChatSwitch = false;
        _mood.reset();
        _timeService.resetForFreshChat();
        _chaosModeService.resetForFreshChat();
        _s.media().resetForFreshChat();
        _nsfwService.resetForFreshChat();
        _relationshipService.resetForFreshChat();
        _expressionService.resetForFreshChat();
        _cast.baseline.greetingEvalPending = false;
        _cast.baseline.isProcessingGreeting = false;
        _scope.setPending(null);
        _s.objectives().resetForChatSwitch();
        _isGrowthPassRunning =
            false; // explicit growth-pass flag zero on setActiveCharacter main path (transient guard; keep reset blocks in sync — growth cache itself is session-scoped and re-cached by _growthDesk.refreshCache in _loadLastSession)
        debugPrint(
          '[Chat] setActiveCharacter: Reset realism state (baseline + runtime transients cleared; was: arousal=$prevArousal, fixation=$prevFixation/$prevFixationLife)',
        );

        await _store.loader.loadLastSession();

        _s.graph().seedPocketsFromCards();

        if (_session.messages.isEmpty) {
          if (_session.currentSessionId == null) {
            await _s.personas.setActivePersona(_s.personas.defaultPersonaId);
          }
          if (_session.activeCharacter!.frontPorchExtensions != null) {
            final ext = _session.activeCharacter!.frontPorchExtensions!;
            _realismChatSwitch = ext.realismEnabled || _s.storage.realismSettings.realismDefault;
            _bbChatSwitch = ext.boonsBogiesChoice ?? true;
            _relationshipService.seedFromCardV2OrExt(shortTermBond: ext.shortTermBond, longTermBond: ext.longTermBond, trustLevel: ext.trustLevel);
            _timeService.seedFromV2OrExt(
              dayCount: ext.dayCount.clamp(1, 9999),
              timeOfDay: ext.timeOfDay,
              storyStartDate: ext.storyStartDate,
              storyStartTime: ext.storyStartTime,
            );
            _s.graph().applySeededPassageOfTime();
            _mood.seed(ext.characterEmotion, ext.emotionIntensity);
            _nsfwService.seedFromV2OrExt(nsfwCooldownEnabled: ext.afterglowEnabled);
            _chaosModeService.seedFromGroupOrExt(ext.chaosModeEnabled || _s.storage.realismSettings.chaosModeDefault, false);
            _needsSimEnabled = _s.needsPass().seedNeedsSim(ext.needsSimChoice);
            _objectivesEnabled = _s.storage.realismSettings.objectivesEnabled;
            _s.controls().setChatPockets(ext.pocketsEnabled);
            _enjoysLowHygiene = ext.enjoysLowHygiene;
            if (_needsSimEnabled) {
              _needsSimulation.initializeFreshWithDefaults(NeedsSimulation.baselinesFromExtensions(ext));
            } else {
              _needsSimulation.clearVector();
            }
            debugPrint(
              '[Chat] V2.5 extensions seeded: realism=$_realismChatSwitch, '
              'bond=${_relationshipService.affectionScore}, trust=${_relationshipService.trustLevel}, day=${_timeService.dayCount}, time=${_timeService.timeOfDay}',
            );

            _s.objectives().writer.importAuthoredTask(ext);
          } else if (_session.currentSessionId == null) {
            _realismChatSwitch = _realismChatSwitch || _s.storage.realismSettings.realismDefault;
            _nsfwService.seedFromV2OrExt(nsfwCooldownEnabled: true);
            _chaosModeService.seedFromGroupOrExt(_s.storage.realismSettings.chaosModeDefault, false);
            _needsSimEnabled = _s.needsPass().seedNeedsSim(null);
            if (_needsSimEnabled) _needsSimulation.initializeFresh();
            _objectivesEnabled = _s.storage.realismSettings.objectivesEnabled;
            _s.controls().setChatPockets(true);
          }

          final opening = _session.activeCharacter!.allGreetings;
          if (opening.isNotEmpty) {
            _session.messages.add(
              ChatMessage(
                text: _cast.greetings.buildFirstMessage(_session.activeCharacter!, greetingText: opening.first),
                sender: _session.activeCharacter!.name,
                metadata: botOpeningMetadata(_store.genSettings.soloBot) ??
                    castGreeting(_store.genSettings.soloScenario, _session.activeCharacter, _s.personas.persona.name),
                isUser: false,
              ),
            );
            _lorebookScanner.scanLatest();
            _clockWriter.writeSlotClock(_session.messages.isEmpty ? null : _session.messages.first, kind: SlotClockWrite.seed);
            if (_session.activeCharacter!.firstMessage.trim().isEmpty) {
              await _cast.greetings.applyGreetingOpeningSeed(card: _session.activeCharacter!, index: 0);
            }
          }
          _session.currentSessionId = DateTime.now().millisecondsSinceEpoch.toString();
          await _store.forker.seedChatWorldsForNewSession();
          await _s.media().seedWikiForNewSession();
          await _store.save();
          _s.objectives().resetForChatSwitch();
          _store.isSummaryGenerating = false; // secondary zero in empty subpath of setActiveCharacter (incomplete zeroing... now complete (see CLAUDE.md))
          _isGrowthPassRunning = false; // growth-pass flag zero in empty subpath of setActiveCharacter (transient guard; keep reset blocks in sync)
          await _growthDesk.refreshCache(); // fresh session id → scope the injection cache to it
        }
        await _s.objectives().loadActiveObjectives();
      }
    } finally {
      if (ownedLoad) _door.cover.endSessionLoad();
    }
  }
}
