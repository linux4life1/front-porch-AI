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

import 'package:flutter/material.dart';
import 'package:front_porch_ai/services/services.dart';

import 'chat_history_dialog.dart';

/// Continue Chat and Manage Chats share the same controls and data handling.
Future<String?> showSessionPickerDialog(
  BuildContext context,
  ChatService chatService,
  String ownerId,
  String characterName, {
  bool allowNew = true,
  String? title,
}) async {
  String? selected;
  await showChatHistoryDialog(
    context: context,
    chatService: chatService,
    loadSessions: () => chatService.getSessionsForId(ownerId),
    startReplacement: false,
    closeOnDeleteCurrent: false,
    title: title ?? 'Continue a chat with $characterName?',
    allowNew: allowNew,
    onOpen: (id) async {
      selected = id;
    },
    onNewChat: () async {
      selected = '__new__';
    },
  );
  return selected;
}
