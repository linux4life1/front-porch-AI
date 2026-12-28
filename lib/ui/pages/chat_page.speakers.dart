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
//
// Speaker and cover resolution for ChatPage: focused participant, character
// image path, bubble speaker (avatar + name color), and star-aware cover.

import 'dart:collection';
import 'dart:io';

import 'package:flutter/material.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/chat_components/chat_components.dart';

/// The member the right sidebar shows. A tapped (pinned) member wins until the
/// next turn starts; otherwise the sidebar follows the speaker — the character
/// generating now, or the one whose reply landed last — and falls back to the
/// cast's host/first member before the chat has a voice of its own.
ChatParticipant? focusedChatParticipant(ChatService chat, String? pinnedId) {
  final cast = chat.cast;
  if (cast.isEmpty) return null;
  if (pinnedId != null) {
    for (final p in cast) {
      if (p.id == pinnedId) return p;
    }
  }
  return chat.activeSpeaker ?? cast.first;
}

class ChatSpeakerResolver {
  const ChatSpeakerResolver({required this.storage, required this.repository});

  final ValueGetter<StorageService> storage;
  final ValueGetter<CharacterRepository> repository;

  File resolveCharImage(String imagePath) {
    return storage().resolveCharacterImage(imagePath);
  }

  (File?, Color?) resolveSpeaker(ChatService chatService, ChatMessage msg) {
    if (msg.isUser) return (null, null);
    final cast = chatService.cast;
    final nonHost = cast.where((p) => !p.isHost).toList();

    ChatParticipant? speaker;
    final stamped = msg.characterId;
    if (stamped != null && stamped.isNotEmpty) {
      for (final p in cast) {
        if (p.id == stamped) {
          speaker = p;
          break;
        }
      }
    }
    if (speaker == null) {
      final byName = cast.where((p) => p.name == msg.sender).toList();
      if (byName.length == 1) speaker = byName.first;
    }

    if (speaker != null && !speaker.isHost) {
      final img = coverFor(chatService, speaker.card);
      final idx = nonHost.indexWhere((p) => p.id == speaker!.id);
      return (img, groupCharacterColor(idx >= 0 ? idx : 0));
    }

    final host = cast.where((p) => p.isHost).firstOrNull;
    final isHostMsg =
        (speaker != null && speaker.isHost) || (host != null && (msg.sender == host.name || (msg.characterId != null && msg.characterId == host.id)));
    final img = (isHostMsg && host != null) ? coverFor(chatService, host.card) : null;
    return (img, null);
  }

  File? coverFor(ChatService chat, CharacterCard card) {
    final lib = chat.originLibraryCardFor(card) ?? card;
    final cover = repository().coverImageFileFor(lib);
    if (cover != null) return cover;
    final path = lib.imagePath ?? card.imagePath;
    if (path == null || path.isEmpty) return null;
    return resolveCharImage(path);
  }
}
