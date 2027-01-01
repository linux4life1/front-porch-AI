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

import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/database/database.dart' hide AvatarImage, World;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';

import 'session_store.dart';

class SessionForker {
  SessionForker(this._d, this._store);

  final SessionDeps _d;
  final SessionStore _store;

  ChatSessionState get _session => _d.session;
  SessionServices get _s => _d.services;
  AppDatabase get _db => _s.db();
  GroupChat? get _activeGroup => _session.activeGroup;

  Future<void> seedChatWorldsForNewSession({List<String>? carryRefs}) async {
    final sid = _session.currentSessionId;
    if (sid == null) return;
    final refs = carryRefs ?? (_activeGroup != null ? _activeGroup!.worldIds : (_session.activeCharacter?.worldNames ?? const <String>[]));
    final loreRefs = carryRefs != null ? null : (_activeGroup != null ? _activeGroup!.loreWorldIds : _session.activeCharacter?.loreWorldNames);
    try {
      if (refs.isNotEmpty || (loreRefs?.isNotEmpty ?? false)) {
        await _s.worlds.applyTemplateWorldsToChat(sid, refs, startAtStar: carryRefs == null, loreRefs: loreRefs);
      }
      await _s.worlds.markChatWorldsDecided(sid);
    } catch (e) {
      debugPrint('[Chat] chat world seed failed: $e');
    }
    await _s.graph().places.reload();
  }

  Future<void> refreshChatWorlds() async {
    await _s.graph().places.reload();
    _d.notify();
  }

  Future<void> renameSession(String sessionId, String name) async {
    final session = await _db.getSessionById(sessionId);
    if (session == null) return;

    await _db.patchSession(
      SessionsCompanion(id: drift.Value(sessionId), name: drift.Value(name.isEmpty ? null : name), updatedAt: drift.Value(DateTime.now())),
    );

    if (sessionId == _session.currentSessionId) {
      _store.sessionName = name.isEmpty ? null : name;
      _d.notify();
    }
  }

  Future<void> updateSessionDescription(String sessionId, String description) async {
    final session = await _db.getSessionById(sessionId);
    if (session == null) return;

    await _db.patchSession(
      SessionsCompanion(id: drift.Value(sessionId), description: drift.Value(description.isEmpty ? null : description), updatedAt: drift.Value(DateTime.now())),
    );

    if (sessionId == _session.currentSessionId) {
      _store.sessionDescription = description.isEmpty ? null : description;
      _d.notify();
    }
  }

  Future<void> forkFromMessage(int messageIndex) async {
    if ((_session.activeCharacter == null && _activeGroup == null) || _session.currentSessionId == null) {
      return;
    }
    final tip = await _store.window.resolveHydratedIndex(messageIndex);
    if (tip == null) return;
    final parentStart = _s.realism().time().startDate;

    await _s.cast().greetings.invalidateGreetingEval();

    final oldSessionId = _session.currentSessionId!;
    _store.today.clearTodayPointer();
    final forkedMessages = _session.messages
        .sublist(0, tip + 1)
        .map(
          (m) => ChatMessage(
            text: m.text,
            sender: m.sender,
            isUser: m.isUser,
            characterId: m.characterId,
            isTranscriptOnly: m.isTranscriptOnly,
            swipes: List.from(m.swipes),
            swipeIndex: (m.swipeIndex >= 0 && m.swipeIndex < m.swipes.length) ? m.swipeIndex : 0,
            swipeDurations: List.from(m.swipeDurations),
            metadata: m.metadata != null ? Map<String, dynamic>.from(m.metadata!) : null,
            swipeMetadata: m.swipeMetadata.map((e) => e != null ? Map<String, dynamic>.from(e) : null).toList(),
          ),
        )
        .toList();

    debugPrint('[Chat] 🟡 forkSession: clearing messages for fork at index $messageIndex');
    _session.messages.clear();
    _session.messages.addAll(forkedMessages);
    _store.history.reset();
    final innerLifeSwitch = _session.innerLifeSwitch;
    _session.currentSessionId = DateTime.now().millisecondsSinceEpoch.toString();
    _session.innerLifeSwitch = innerLifeSwitch;
    _store.computeAbsenceGap(const []); // fresh session — no real-world gap (Living Time §2)
    await seedChatWorldsForNewSession(carryRefs: _s.graph().places.slots.allIds);
    await _s.media().copyWikiForForkedSession(oldSessionId);
    _store.parentSessionId = oldSessionId;
    _store.forkIndex = tip;
    _store.genSettings = _store.genSettings.copy(); // inherit parent's overrides
    _store.summary = '';
    _store.summaryLastIndex = _session.messages.length;
    _store.selectedLooks.clear();
    _store.summaryPaused = false;
    _store.isSummaryGenerating = false;
    _s.graph().growthPassRunning = false;

    if (_session.messages.isNotEmpty) {
      await _store.walk.restoreWalkingBack(fromIndex: _session.messages.length - 1, seedClockIfUnstamped: true);
      _s.clockWriter().applyForkPointClock(parentStartDate: parentStart);
    }

    await _store.save();
    await _s.growthStore().copySessionTo(oldSessionId, _session.currentSessionId!, cursor: _session.messages.length);
    await _s.journal().copySessionTo(oldSessionId, _session.currentSessionId!, cursor: _session.messages.length);
    await _s.growthDesk().refreshCache();
    _d.notify();
  }
}
