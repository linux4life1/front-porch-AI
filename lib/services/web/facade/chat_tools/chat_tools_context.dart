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
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/streaming/stream_hub.dart';

class ChatToolsContext {
  ChatToolsContext(this.chat, this.storage, this._hub);

  final ChatService chat;
  final StorageService storage;
  final StreamHub? _hub;

  void notify() => _hub?.broadcastChatUpdate();

  ChatParticipant? focusedParticipant(String? id) {
    if (id == null) return null;
    for (final p in chat.cast) {
      if (p.id == id) return p;
    }
    return null;
  }

  bool isGuestFocus(ChatParticipant? focused) => focused != null && !focused.isHost && !chat.isGroupMode;

  ChatParticipant? growthOwner(String? participantId) {
    final focused = focusedParticipant(participantId);
    if (focused != null) return focused;
    for (final p in chat.cast) {
      if (p.isHost) return p;
    }
    return chat.cast.firstOrNull;
  }
}
