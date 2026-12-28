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

import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;

import 'package:front_porch_ai/database/database.dart' hide AvatarImage, World;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/utils/utils.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';

import 'session_store.dart';

class SessionLoader {
  SessionLoader(this._d, this._store);

  final SessionDeps _d;
  final SessionStore _store;

  ChatSessionState get _session => _d.session;
  SessionServices get _s => _d.services;
  SessionShellHooks get _h => _d.hooks;
  AppDatabase get _db => _s.db();
  GroupChat? get _activeGroup => _session.activeGroup;
  CastDoor get _cast => _s.cast();
  TimeService get _timeService => _s.realism().time();

  Future<void> loadLastSession() async {
    if (_session.activeCharacter == null && _activeGroup == null) return;

    List<Session> sessions;
    if (_activeGroup != null) {
      sessions = await _db.getSessionsForGroup(_activeGroup!.id);
    } else if (_session.activeCharacter?.dbId != null) {
      sessions = await _db.getSessionsForCharacter(_session.activeCharacter!.dbId!);
    } else {
      _store.genSettings = _store.freshGenerationSettings();
      return;
    }

    sessions = sessions.where((session) => !_store.deletingSessionIds.contains(session.id)).toList();
    if (sessions.isEmpty) {
      debugPrint('[Chat] _loadLastSession: No previous sessions found');
      _store.parentSessionId = null;
      _store.forkIndex = null;
      _s.expression().resetForFreshChat();
      _timeService.resetForFreshChat();
      _store.today.clearTodayPointer();
      if (_activeGroup != null) {
        _s.realism().groups.afterglowOn = groupAfterglowIn(_activeGroup!.defaultMemberRealismState);
        final timeSeed = parseGroupTimeSeedOf(_activeGroup!);
        if (timeSeed != null) {
          _timeService.seedFromV2OrExt(
            dayCount: timeSeed.dayCount,
            timeOfDay: timeSeed.timeOfDay,
            storyStartDate: timeSeed.storyStartDate,
            storyStartTime: timeSeed.storyStartTime,
          );
          _s.graph().applySeededPassageOfTime();
        }
      }
      _s.realism().nsfw().resetForFreshChat();
      _s.lorebook().resetLorebookTriggerState();
      _s.objectives().resetForChatSwitch();
      _store.summaryPaused = false;
      _store.isSummaryGenerating = false;
      _s.graph().growthPassRunning = false;
      _s.growthStore().invalidate(); // no session — nothing to inject
      _store.selectedLooks.clear(); // 0-session: no per-chat look selection
      _store.genSettings = _store.freshGenerationSettings();
      _s.prompts().source.armPickerIfDue(); // prompt-picker SOW: a card with no saved session is a new chat
      _s.prompts().budget.clear();
      return;
    }

    final lastSession = sessions.reduce((a, b) => b.updatedAt.isAfter(a.updatedAt) ? b : a);
    await _store.scalars.activateSessionPersona(lastSession);
    await _cast.greetings.invalidateGreetingEval();
    _store.preserveSessionPersona = true;
    try {
      _session.currentSessionId = lastSession.id;
      _store.genSettings = ChatGenerationSettings.fromJsonString(lastSession.generationSettings);
      try {
        await _store.hydrator.openSessionMessages(lastSession.id);
      } catch (e) {
        print('Error loading chat session: $e');
      }
      await _s.graph().places.reload();
      await _store.scalars.hydrate(lastSession);

      if (_activeGroup != null) {
        if (await _store.groupState.loadGroupRealismState(lastSession)) {
          await _store.save();
        }
      } else {
        _store.groupState.loadSceneGuests(lastSession);
      }
      await _cast.greetings.reapplyOpeningOverlayIfNeeded();
      await _s.clockWriter().reloadSessionClockThenSync(lastSession);
    } finally {
      _store.preserveSessionPersona = false;
    }

    _s.objectives().resetForChatSwitch();

    unawaited(_store.scalars.maybeImportPorchMemories());
    unawaited(_s.birthdays().ensure());
    scoreStartIfSavedBlocked(lastSession);
  }

  Future<List<Map<String, dynamic>>> getSessionsForId(String charId) async {
    List<Session> dbSessions;
    if (charId.startsWith('group_')) {
      final groupId = charId.replaceFirst('group_', '');
      dbSessions = await _db.getSessionsForGroup(groupId);
    } else {
      final allChars = await _db.getAllCharacters();
      final match = allChars.where((c) => c.id == charId).firstOrNull ?? allChars.where((c) {
        if (c.imagePath == null) return false;
        return path.basenameWithoutExtension(c.imagePath!) == charId;
      }).firstOrNull;
      if (match != null) {
        dbSessions = await _db.getSessionsForCharacter(match.id);
      } else {
        dbSessions = [];
      }
    }

    final ids = [for (final s in dbSessions) s.id];
    final stats = await _db.getSessionListStats(ids);
    final lastModels = await _db.getSessionLastModels(ids);

    List<Map<String, dynamic>> sessions = [];
    for (final s in dbSessions) {
      final date = s.createdAt;

      final stat = stats[s.id];
      String preview = 'New Conversation';
      if (s.name != null && s.name!.isNotEmpty) {
        preview = s.name!;
      } else if (stat?.previewSwipes != null) {
        try {
          final swipes = List<String>.from(jsonDecode(stat!.previewSwipes!));
          preview = (stat.previewIndex >= 0 && stat.previewIndex < swipes.length) ? swipes[stat.previewIndex] : (swipes.isNotEmpty ? swipes.first : '');
          if (preview.length > 50) preview = '${preview.substring(0, 50)}...';
        } catch (_) {
          /* no-op */
        }
      }

      sessions.add({
        'id': s.id,
        'date': date,
        'preview': preview,
        'message_count': stat?.count ?? 0,
        'user_message_count': stat?.userCount ?? 0,
        'is_current': s.id == _session.currentSessionId,
        if (lastModels[s.id] != null) 'last_model': lastModels[s.id],
        if (s.name != null) 'session_name': s.name,
        if (s.description != null) 'session_description': s.description,
        if (s.parentSession != null) 'parent_session': s.parentSession,
        if (s.forkIndex != null) 'fork_index': s.forkIndex,
      });
    }

    // Keep the DB's newest-first order, including its rowid tie-break for
    // sessions whose stored creation times fall in the same second.
    return sessions;
  }

  Future<List<Map<String, dynamic>>> getSessions() async {
    if (_session.activeCharacter == null && _activeGroup == null) return [];
    final charId = _activeGroup == null
        ? _session.activeCharacter?.dbId ?? _h.ragCharacterId()
        : _h.ragCharacterId();
    return getSessionsForId(charId);
  }

  Future<void> startNewChat({String? personaId}) => _whileSwitchingChat(() async {
    await _s.turn().stops.cancelAndWaitForGeneration();
    await _s.turn().waitForTurnToSettle();
    await _store.newChat.open(personaId: personaId);
  });

  Future<void> loadSession(String sessionId) => _whileSwitchingChat(() => _openSession(sessionId));

  Future<void> _whileSwitchingChat(Future<void> Function() body) async {
    _store.chatSwitches++;
    try {
      await body();
    } finally {
      _store.chatSwitches--;
    }
  }

  Future<void> _openSession(String sessionId) async {
    if (_store.deletingSessionIds.contains(sessionId)) return;
    if (_session.activeCharacter == null && _activeGroup == null) return;

    await _s.turn().waitForTurnToSettle();
    if (_session.currentSessionId != sessionId) {
      _timeService.clearCapturedClock();
      await _store.save();
      _store.today.clearTodayPointer();
    }

    _cast.idle.cancelIdleTimer();
    _cast.idle.hasCompletedExchange = false;
    _cast.away.state.reset();

    final session = await _db.getSessionById(sessionId);
    if (session == null) return;

    await _cast.greetings.invalidateGreetingEval();

    await _store.scalars.activateSessionPersona(session);

    _store.genSettings = ChatGenerationSettings.fromJsonString(session.generationSettings);

    final sameSession = _session.currentSessionId == sessionId;
    final liveRecap = sameSession ? _store.summary : '';
    try {
      _session.currentSessionId = sessionId;
      await _store.hydrator.openSessionMessages(sessionId);

      for (final msg in _session.messages) {
        if (msg.swipeIndex < 0 || msg.swipeIndex >= msg.swipes.length) {
          msg.swipeIndex = 0;
        }
      }

      await _s.graph().places.reload();
      _db.patchSession(SessionsCompanion(id: drift.Value(sessionId), updatedAt: drift.Value(DateTime.now())));
      var rekeyedGroupStores = false;
      if (_activeGroup == null) {
        final guests = _cast.guests;
        guests.state.pendingDeparture = null;
        guests.state.pendingPickerFilter = null;
        guests.resetActivityState();
        guests.state.turnsSinceCastScan = 0;
        guests.state.pendingDetection = null;
        guests.state.offeredOrIgnoredNames.clear();
        _s.sceneMoves.reset(); // Slice 6: stale offers die with the session too.
        _store.groupState.loadSceneGuests(session);
      } else {
        rekeyedGroupStores = await _store.groupState.loadGroupRealismState(session);
      }
      await _store.scalars.hydrate(session);
      if (rekeyedGroupStores) {
        await _store.save();
      }
      if (sameSession && liveRecap.isNotEmpty && _store.summary != liveRecap) {
        _store.summary = liveRecap;
        await _s.journal().persistRecap(sessionId, liveRecap);
      }
      await _cast.greetings.reapplyOpeningOverlayIfNeeded();
      await _s.clockWriter().reloadSessionClockThenSync(session);

      final objectives = _s.objectives();
      objectives.resetForChatSwitch();
      if (_activeGroup != null) {
        await objectives.loadObjectivesForCurrentSpeaker();
      } else {
        await objectives.loadActiveObjectives();
      }

      _d.notify();
      unawaited(_store.scalars.maybeImportPorchMemories());
      unawaited(_s.birthdays().ensure());
      scoreStartIfSavedBlocked(session);
    } catch (e) {
      debugPrint('[Chat] Error loading session $sessionId: $e');
    }
  }

  void scoreStartIfSavedBlocked(Session s) {
    final rs = _s.storage.realismSettings;
    final owed = rs.realismStartOwed.contains(s.id);
    if (!owed && !rs.savedWhileRealismBlocked(s.updatedAt)) return;
    if (owed) unawaited(rs.settleRealismStart(s.id));
    _s.controls().onRealismStarted();
  }
}
