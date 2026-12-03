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

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/database/database.dart' show AppDatabase;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_repository.dart';
import 'package:front_porch_ai/services/chat/chat_lifetime.dart';
import 'package:front_porch_ai/services/chat/chat_wiring.dart';
import 'package:front_porch_ai/services/chat/planner_today_fate.dart';
import 'package:front_porch_ai/services/kobold_service.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/tool_choice_style_probe.dart';

class ChatBindings {
  ChatBindings({
    required KoboldService kobold,
    required StorageService storage,
    required BoundServices bound,
    required ChatLifetime life,
    required ChatWiring wiring,
    required void Function() notify,
  }) : _kobold = kobold,
       _storage = storage,
       _bound = bound,
       _life = life,
       _w = wiring,
       _notify = notify;

  final KoboldService _kobold;
  final StorageService _storage;
  final BoundServices _bound;
  final ChatLifetime _life;
  final ChatWiring _w;
  final void Function() _notify;

  StreamSubscription<String>? _deletedChats;

  void init() {
    _w.forwardDoorNotify(_w.mediaDoor);
    _w.forwardDoorNotify(_w.actionsDoor);
    _w.realism.transport.probe.addListener(_notify);
    _w.realism.transport.wireToolVerdicts();
    _storage.addListener(_onBackendIdentityMaybeChanged);
    _storage.addListener(_w.controlsDoor.permission.settingsChanged);
    _w.sessionStore.today.onTodayAbandoned = (held) {
      final planner = _w.realism.planner;
      unawaited(planner.journalResolvedToday(held, fate: PlannerTodayFate.abandoned));
      unawaited(planner.deactivateTodayObjective());
    };
  }

  void dispose() {
    _life.dispose();
    _w.castDoor.idle.cancelIdleTimer();
    _w.turnEngine.progress.cancelStreamNotifyThrottle();
    _w.castDoor.guests.state.statusClearTimer?.cancel();
    _bound.characters?.removeListener(_onCharacterLibraryChanged);
    _storage.removeListener(_onBackendIdentityMaybeChanged);
    _storage.removeListener(_w.controlsDoor.permission.settingsChanged);
    _bound.llmProvider?.removeListener(_onBackendIdentityMaybeChanged);
    _w.realism.transport.probe.removeListener(_notify);
    _w.realism.toolSupportTester.dispose();
    _w.lanes.dispose();
    unawaited(_deletedChats?.cancel());
  }

  void updateDatabase(AppDatabase db) {
    _bound.db = db;
    _bound.memory?.updateDatabase(db);
    unawaited(_deletedChats?.cancel());
    _deletedChats = db.deletedSessions.listen(_letGoOfDeletedChat);
  }

  void _letGoOfDeletedChat(String chat) {
    try {
      _kobold.forgetChat(chat);
    } on Object catch (e) {
      debugPrint('[Chat] letting go of a deleted chat\'s cache failed: $e');
    }
    unawaited(
      _storage.realismSettings.settleRealismStart(chat).catchError((Object e) {
        debugPrint('[Realism] forgetting a deleted chat\'s scan failed: $e');
      }),
    );
  }

  void setCharacterRepository(CharacterRepository repo) {
    if (identical(_bound.characters, repo)) return;
    _bound.characters?.removeListener(_onCharacterLibraryChanged);
    _bound.characters = repo;
    repo.addListener(_onCharacterLibraryChanged);
  }

  void setLLMProvider(LLMProvider provider) {
    if (identical(_bound.llmProvider, provider)) return;
    _bound.llmProvider?.removeListener(_onBackendIdentityMaybeChanged);
    _bound.llmProvider = provider;
    provider.addListener(_onBackendIdentityMaybeChanged);
  }

  void _onBackendIdentityMaybeChanged() {
    if (_life.disposed) return;
    ToolChoiceStyleProbe.instance.reset(_w.realism.transport.backendIdentity);
    _w.realism.toolSupportTester.onBackendMaybeChanged();
  }

  void _onCharacterLibraryChanged() {
    if (_life.disposed) return;
    final guests = _w.castDoor.guests;
    if (guests.state.busy || guests.state.ids.isEmpty) return;
    final token = _w.session.currentSessionId;
    scheduleMicrotask(() {
      if (_w.castDoor.sceneChanged(token) || guests.state.busy || guests.state.ids.isEmpty) {
        return;
      }
      guests.resolveSceneGuestCards();
    });
  }
}

Map<String, dynamic>? lastRagReceiptIn(List<ChatMessage> messages) {
  for (final m in messages.reversed) {
    if (m.isUser || m.sender == 'System') continue;
    return (m.activeMetadata?['rag_receipt'] as Map?)?.cast<String, dynamic>();
  }
  return null;
}
