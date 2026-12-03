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

import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/database/database.dart' hide AvatarImage, World;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/utils/utils.dart';

import 'session_store.dart';

class GroupStateLoad {
  GroupStateLoad(this._d, this._store);

  final SessionDeps _d;
  final SessionStore _store;

  SessionServices get _s => _d.services;
  RealismScope get _scope => _s.realism();
  GroupChat? get _activeGroup => _d.session.activeGroup;
  GroupSessionConfig get _group => _store.groupConfig;
  SceneGuestState get _sceneGuest => _s.cast().guests.state;

  void loadSceneGuests(Session? session) {
    _sceneGuest.ids.clear();
    _sceneGuest.cards.clear();
    _sceneGuest.nextQueuedSpeakerId = null;
    final stateJson = session?.groupRealismState;
    _s.loreTimers().hydrate(stateJson);
    if (stateJson == null || stateJson.isEmpty || stateJson == '{}') return;
    try {
      final decoded = jsonDecode(stateJson);
      if (decoded is Map && decoded['sceneGuests'] is List) {
        for (final id in decoded['sceneGuests'] as List) {
          final s = id?.toString();
          if (s != null && s.isNotEmpty) _sceneGuest.ids.add(s);
        }
      }
    } catch (e) {
      debugPrint('[SceneGuest] Failed to parse sceneGuests from session: $e');
      return;
    }
    if (_sceneGuest.ids.isNotEmpty) {
      _s.cast().guests.resolveSceneGuestCards();
    }
  }

  Future<bool> loadGroupRealismState(Session? session) async {
    _s.cast().directorScene.hydrate(_activeGroup == null ? null : session?.groupRealismState);
    _s.autoChat.clear(); // a paused run belongs to the chat it ran in
    if (_activeGroup == null) return false;
    final groupStore = _scope.groups;

    String? stateJson = session?.groupRealismState;

    _s.loreTimers().hydrate(stateJson);
    final directing = directingFromSessionBlob(stateJson);
    if (directing != null) _d.session.groupManager?.setObserverMode(directing);

    if (stateJson == null || stateJson.isEmpty || stateJson == '{}') {
      stateJson = _activeGroup!.defaultMemberRealismState;
    }
    groupStore.afterglowOn = groupAfterglowIn(stateJson);

    groupStore.members = {};
    _group.authorNotes = {};
    _group.authorNoteStrengths = {};
    _group.characterSystemPrompts = {};
    _group.characterRAGPriorities = {};

    if (stateJson.isNotEmpty && stateJson != '{}') {
      try {
        final decoded = jsonDecode(stateJson);
        if (decoded is Map) {
          final map = Map<String, dynamic>.from(decoded);

          final perChar = map['perChar'] ?? map; // support both wrapped and direct formats during transition
          if (perChar is Map) {
            groupStore.members = perChar.map((k, v) => MapEntry(k.toString(), GroupMemberRealism.fromJson(v as Map)));
          }
          final hygieneAck = map['hygiene_crisis_acked'];
          if (hygieneAck is List) {
            final needsSimulation = _scope.needs();
            applyNeedsPersist(needsSimulation, {'vector': needsSimulation.vector, 'hygiene_crisis_acked': hygieneAck});
          }

          final notes = map['authorNotes'];
          if (notes is Map) {
            _group.authorNotes = notes.map((k, v) => MapEntry(k.toString(), (v ?? '').toString()));
          }

          final strengths = map['authorNoteStrengths'];
          if (strengths is Map) {
            _group.authorNoteStrengths = strengths.map(
              (k, v) => MapEntry(k.toString(), (v as num?)?.toInt() ?? _store.authorNoteStrength),
            );
          }

          final sysPrompts = map['characterSystemPrompts'];
          if (sysPrompts is Map) {
            _group.characterSystemPrompts = sysPrompts.map((k, v) => MapEntry(k.toString(), (v ?? '').toString()));
          }

          if (map.containsKey('ragEnabled')) {
            _group.ragEnabled = map['ragEnabled'] as bool? ?? true;
          }
          if (map.containsKey('retrievalCount')) {
            _group.retrievalCount = (map['retrievalCount'] as num?)?.toInt() ?? 4;
          }
          if (map.containsKey('memoryBudgetPercent')) {
            _group.memoryBudgetPercent = (map['memoryBudgetPercent'] as num?)?.toDouble() ?? 10.0;
          }

          final ragPrios = map['characterRAGPriorities'];
          if (ragPrios is Map) {
            _group.characterRAGPriorities = ragPrios.map((k, v) => MapEntry(k.toString(), (v as num).toDouble()));
          }

          final objectives = _s.objectives();
          objectives.groupObjectives.clear();
          final objMap = map['objectives'];
          if (objMap is Map) {
            objMap.forEach((charId, list) {
              if (list is List) {
                objectives.groupObjectives[charId.toString()] = [];
              }
            });
          }

          debugPrint(
            '[GroupState v30] Loaded realism state for ${groupStore.members.length} characters '
            '(session + group defaults) for group ${_activeGroup!.name}',
          );
        }
      } catch (e) {
        debugPrint('[GroupState v30] Failed to parse group realism state JSON: $e');
        groupStore.members = {};
      }
    }
    return _d.hooks.rekeyGroupStores();
  }
}
