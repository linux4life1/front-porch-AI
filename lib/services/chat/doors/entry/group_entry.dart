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

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;

import 'package:front_porch_ai/database/database.dart' hide AvatarImage, World;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/group_chat_repository.dart';
import 'package:front_porch_ai/services/group_turn_manager.dart';
import 'package:front_porch_ai/services/macro_resolver.dart';

import 'entry_door.dart';
import 'group_member_starts_away.dart';
import 'group_start_seeds.dart';

class GroupEntry {
  GroupEntry(this._door, this._d);

  final EntryDoor _door;
  final EntryDeps _d;

  ChatSessionState get _session => _d.session;
  EntryServices get _s => _d.services;
  SessionShellHooks get _sh => _d.shared;
  SessionStore get _store => _d.sessions();
  GroupSessionConfig get _group => _store.groupConfig;
  RealismScope get _scope => _s.realism();
  CastDoor get _cast => _s.cast();
  SceneGuestState get _sceneGuest => _cast.guests.state;
  GroupChat? get _activeGroup => _session.activeGroup;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;
  GroupRealismStore get _groupStore => _scope.groups;
  Map<String, GroupMemberRealism> get _groupRealism => _groupStore.members;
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
  MacroResolver get _macroResolver => _s.macros;
  bool get _realismEnabled => _scope.realismEnabled();
  String _getCharacterIdFromCard(CharacterCard c) => _sh.characterIdFor(c);

  set _realismChatSwitch(bool on) => _s.controls().setChatRealism(on);

  bool get _needsSimEnabled => _scope.needsSimEnabled();
  set _needsSimEnabled(bool on) => _s.controls().needsSimEnabled = on;
  set _enjoysLowHygiene(bool on) => _s.controls().chatEnjoysLowHygiene = on;
  set _isGrowthPassRunning(bool on) => _s.graph().growthPassRunning = on;

  Future<void> setActiveGroup(
    GroupChat group, {
    GroupChatRepository? groupRepo,
  }) async {
    final ownedLoad = !_store.isLoadingSession;
    _door.cover.beginSessionLoad();
    try {
      await _s.turn().stops.cancelAndWaitForGeneration();
      await _door.cover.waitForTurnToSettle();
      await _store.save();
      _s.turn().progress.generationEpoch++;
      _session.currentSessionId = null;

      _cast.idle.cancelIdleTimer();
      _cast.idle.hasCompletedExchange = false;
      _cast.away.state.reset();

      _store.authorNote = '';
      _store.authorNoteStrength = 4;
      _store.authorNoteEnabled = true;
      _store.summary = '';
      _store.summaryLastIndex = 0;
      _store.selectedLooks
          .clear(); // fresh group: drop prior chat's per-chat look selection (keep reset blocks in sync)
      _store.summaryPaused =
          false; // explicit secondary zero for _summaryPaused (symmetric; incomplete zeroing... now complete (see CLAUDE.md); see keep-sync + journal_maintenance)
      _store.isSummaryGenerating =
          false; // explicit secondary zero on setActiveGroup (incomplete zeroing ... now complete; keep-sync lists + journal_maintenance + " ; authority for needs deltas thin path)") + "needsSimulation. (reason support kept for Director chips) ; cleared via sim initializeFresh/clearVector/resetBuffers on all paths; now complete)"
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

      if (_s.characters() == null) return;

      _session.activeCharacter = null;
      _mood.reset();
      _realismChatSwitch = false;
      _needsSimEnabled = false;
      _enjoysLowHygiene = false;
      _needsSimulation.clearVector();
      _needsSimulation.resetBuffers();
      _relationshipService.resetForFreshChat();
      _expressionService.resetForFreshChat();
      _timeService.resetForFreshChat();
      _nsfwService.resetForFreshChat();
      _lorebookScanner.resetLorebookTriggerState();

      if (_s.storage.backendSettings.autostartOnChatOpen) {
        _s.llmProvider()?.ensureManagedBackendIsRunning();
      }

      debugPrint(
        '[Chat] 🟡 setActiveGroup: clearing messages ' '(had ${_session.messages.length}) for group ${group.name}',
      );
      await _cast.greetings.invalidateGreetingEval();
      _session.messages.clear();
      _cast.greetings.greetingIndex = 0;
      _store.history.reset();
      _store.today.clearTodayPointer();
      _store.parentSessionId = null;
      _store.forkIndex = null;

      List<GroupMember> memberRows = const [];
      try {
        final effectiveGroupRepo = groupRepo ?? _door.groupRepository;
        if (effectiveGroupRepo != null) {
          memberRows = await effectiveGroupRepo.getMembersForGroup(group.id);
        } else {
          final db = await AppDatabase.instance();
          final rows = await db.getGroupMembers(group.id);
          memberRows = rows.map(GroupMember.fromRow).toList();
        }
      } catch (e) {
        debugPrint('[Chat] Failed to load group members for ${group.id}: $e');
        memberRows = const [];
      }

      final resolved = <CharacterCard>[];
      for (final m in memberRows) {
        if (m.avatarFilename != null) {
          final p = path.join(
            _s.storage.groupsDir.path, group.id, 'avatars', m.avatarFilename!,
          );
          if (!await File(p).exists()) {
            debugPrint(
              '[Chat] Group member ${m.name} has no avatar file at $p — including without image',
            );
          }
          resolved.add(m.toCharacterCard(resolvedImagePath: p));
        } else {
          resolved.add(m.toCharacterCard(resolvedImagePath: ''));
        }
      }

      // library character's expression images so expressions work in groups.
      _door.roster.inheritGroupExpressionAvatars(resolved);

      _session.groupManager ??= GroupTurnManager();
      _session.groupManager!.enterGroup(
        group, resolved, startInDirectorMode: group.directorMode,
      );

      _chaosModeService.resetForFreshChat();
      _s.media().resetForFreshChat();
      _chaosModeService.seedFromGroupOrExt(
        group.chaosModeEnabled || _s.storage.realismSettings.chaosModeDefault, group.chaosNsfwEnabled,
      );
      if (_session.messages.isEmpty && _activeGroup != null) {
        await _store.groupState.loadGroupRealismState(null);
        _groupStore.members = groupStartMembers(
          group, resolved, _getCharacterIdFromCard,
        );

        if (_groupRealism.isNotEmpty) {
          _realismChatSwitch = true;
          _needsSimEnabled =
              _s.storage.realismSettings.needsSimDefault && _groupRealism.values.any((state) {
                final n = state.needs;
                return n != null && n.isNotEmpty;
              });
          if (_needsSimEnabled) {
            final defaults = <String, int>{
              'hunger': 80, 'bladder': 80, 'energy': 80, 'social': 80, 'fun': 80, 'hygiene': 80, 'comfort': 80,
            };
            _needsSimulation.initializeFreshWithDefaults(defaults);
          }
          debugPrint(
            '[GroupRealism] Promoted definition realism/needs on fresh group entry ' '(realism=$_realismEnabled, needs=$_needsSimEnabled, chars=${_groupRealism.length})',
          );
        }
      }

      _group.characterSystemPrompts.addAll(group.characterSystemPrompts);
      _group.seedNewChatDefaults(group);

      await _s.objectives().writer.seedImportedMemberObjectivesIfPresent();

      _lorebookScanner.resetLorebookTriggerState();

      _s.objectives().resetForChatSwitch();
      _store.summaryPaused =
          false; // explicit secondary zero for _summaryPaused (symmetric; group fresh entry zero)
      _store.isSummaryGenerating =
          false; // secondary flag zero for the journal recap state (stateless/prompt-only; see incomplete zeroing ... now complete + keep-sync lists)
      _isGrowthPassRunning =
          false; // growth-pass flag zero on group fresh entry (transient guard; keep reset blocks in sync)

      await _store.loader.loadLastSession();

      _s.graph().seedGroupPocketsSwitches();
      _s.graph().seedPocketsFromCards();

      if (_activeGroup != null) {
        await _s.objectives().loadObjectivesForCurrentSpeaker();
      }

      await _s.objectives().writer.seedImportedMemberObjectivesIfPresent();

      if (_session.messages.isEmpty && _groupCharacters.isNotEmpty) {
        if (_session.currentSessionId == null) {
          await _s.personas.setActivePersona(_s.personas.defaultPersonaId);
          seedMemberStartsAway(
            _groupCharacters, _groupStore, idOf: _getCharacterIdFromCard,
          );
        }
        for (final c in _groupCharacters) {
          _s.objectives().writer.importAuthoredTask(
            c.frontPorchExtensions, target: c,
          );
        }

        String greetingText;
        String greetingSender;
        String? greetingCharId;

        if (!greetingFirstMesEmpty(group.firstMessage)) {
          greetingText = _macroResolver.resolve(
            group.firstMessage, MacroContext(userName: _s.personas.persona.name), section: 'greeting',
          );
          greetingSender = group.name;
          greetingCharId = null;
        } else {
          final first = _groupCharacters.first;
          greetingText = _cast.greetings.memberOpeningGreetingText(first);
          greetingSender = first.name;
          greetingCharId = _getCharacterIdFromCard(first);
        }

        if (greetingText.isNotEmpty) {
          _session.messages.add(
            ChatMessage(
              text: greetingText, sender: greetingSender, isUser: false, characterId: greetingCharId, metadata: scenarioOpeningMetadata(
                _store.genSettings.groupScenarios[greetingCharId],
              ),
            ),
          );
          _lorebookScanner.scanLatest();
          _clockWriter.writeSlotClock(
            _session.messages.isEmpty ? null : _session.messages.first, kind: SlotClockWrite.seed,
          );
          if (greetingFirstMesEmpty(group.firstMessage) &&
              greetingFirstMesEmpty(_groupCharacters.first.firstMessage)) {
            await _cast.greetings.applyGreetingOpeningSeed(
              card: _groupCharacters.first, index: 0,
            );
          }
        }
        _session.currentSessionId = DateTime.now().millisecondsSinceEpoch
            .toString();
        await _store.forker.seedChatWorldsForNewSession();
        await _store.save();
      }

      await _growthDesk.refreshCache();
    } finally {
      if (ownedLoad) _door.cover.endSessionLoad();
    }
  }
}
