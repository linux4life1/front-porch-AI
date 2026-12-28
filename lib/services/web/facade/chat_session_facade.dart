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

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/utils/utils.dart';

class ChatSessionFacade {
  ChatSessionFacade(this._chat, this._characters, this._notify, {void Function()? onSelectionChanged}) : _notifySelection = onSelectionChanged ?? _notify;

  final ChatService _chat;
  final CharacterRepository _characters;
  final void Function() _notify;
  final void Function() _notifySelection;

  Future<List<Map<String, dynamic>>> list({String? characterId, String? groupId}) async {
    List<Map<String, dynamic>> raw;
    if (groupId != null && groupId.isNotEmpty) {
      raw = await _chat.getSessionsForId('group_$groupId');
    } else if (characterId != null && characterId.isNotEmpty) {
      final card = _characters.characters.where((c) => c.dbId == characterId).firstOrNull;
      raw = card == null ? const [] : await _chat.getSessionsForId(card.dbId ?? card.stableGroupId);
    } else {
      raw = await _chat.getSessions();
    }
    return raw.map((s) {
      final date = s['date'];
      return {...s, 'date': date is DateTime ? date.toIso8601String() : date};
    }).toList();
  }

  Future<String?> apply({
    String? action,
    String? sessionId,
    List<String>? sessionIds,
    String? name,
    String? description,
    bool startReplacement = true,
  }) async {
    final before = _chat.currentSessionId;
    if (action == 'new') {
      await _chat.startNewChat();
    } else if (action == 'delete') {
      if (sessionId == null || sessionId.isEmpty) return null;
      await _chat.deleteSession(sessionId, startReplacement: startReplacement);
    } else if (action == 'delete-many') {
      if (sessionIds == null || sessionIds.isEmpty) return null;
      await _chat.deleteSessions(
        sessionIds,
        startReplacement: startReplacement,
      );
    } else if (action == 'rename') {
      if (sessionId == null || sessionId.isEmpty) return null;
      await _chat.renameSession(sessionId, name ?? '');
      await _chat.updateSessionDescription(sessionId, description ?? '');
    } else if (sessionId != null) {
      await _chat.loadSession(sessionId);
    } else {
      return null;
    }
    final after = _chat.currentSessionId;
    if (after != before) {
      _notifySelection();
    } else {
      _notify();
    }
    return after;
  }

  Future<String?> fork(int messageIndex) async {
    final before = _chat.currentSessionId;
    await _chat.forkFromMessage(messageIndex);
    final after = _chat.currentSessionId;
    if (after == null || after == before) return null;
    _notifySelection();
    return after;
  }
}
