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
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chat/archive_search.dart';
import 'package:front_porch_ai/ui/dialogs/dialogs.dart';
import 'package:front_porch_ai/ui/pages/chat_page.dart';
import 'package:front_porch_ai/ui/pages/home/dialogs/session_picker_dialog.dart';
import 'package:front_porch_ai/ui/pages/home/open_chat_env.dart';
import 'package:front_porch_ai/utils/utils.dart';

class HomeChatOpener {
  HomeChatOpener({required this.context, required this.isMounted, required this.onChatClosed});

  final BuildContext context;
  final bool Function() isMounted;

  final VoidCallback onChatClosed;

  bool _openingChat = false;

  static bool _openChatEnvConsumed = false;

  Future<void> _pushChatWhile(Future<void> load) async {
    if (!isMounted()) {
      await load;
      return;
    }
    final nav = Navigator.of(context);
    final route = nav.push(MaterialPageRoute(builder: (_) => const ChatPage()));
    try {
      await load;
    } catch (e, st) {
      debugPrint('[Home] open chat failed: $e\n$st');
      if (isMounted() && nav.canPop()) {
        nav.pop();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not open chat: $e')));
      }
      return;
    }
    await route;
    if (isMounted()) onChatClosed();
  }

  Future<void> openArchiveHit(ArchiveSearch archive, ArchiveSearchHit hit) async {
    if (_openingChat || !isMounted()) return;
    _openingChat = true;
    try {
      final chat = Provider.of<ChatService>(context, listen: false);
      final chars = Provider.of<CharacterRepository>(context, listen: false);
      final groups = Provider.of<GroupChatRepository>(context, listen: false);
      if (await archive.liveIndex(hit) == null) {
        throw StateError('This saved message no longer exists.');
      }
      if (!isMounted()) return;
      chat.beginSessionLoad();
      try {
        if (hit.owner.kind == 'group') {
          final group = groups.getById(hit.owner.id);
          if (group == null) {
            throw StateError('This group is no longer in the library.');
          }
          await chat.setActiveGroup(group, groupRepo: groups);
        } else {
          final card = chars.characters.where((c) => c.dbId == hit.owner.id).firstOrNull;
          if (card == null) {
            throw StateError('This character is no longer in the library.');
          }
          await chat.setActiveCharacter(card);
        }
        await chat.loadSession(hit.sessionId);
      } finally {
        chat.endSessionLoad();
      }
      await chat.sessionStore.window.awaitHistoryHydrated();
      final index = await archive.liveIndex(hit);
      if (chat.currentSessionId != hit.sessionId || index == null || index >= chat.messages.length || chat.hasOlderHistory) {
        throw StateError('This saved message is no longer available.');
      }
      if (!isMounted()) return;
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatPage(initialMessageIndex: index)));
      if (isMounted()) onChatClosed();
    } catch (e) {
      debugPrint('Could not open archive result: $e');
      if (isMounted()) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not open chat: $e')));
      }
    } finally {
      _openingChat = false;
    }
  }

  void maybeOpenChatFromEnv() {
    if (_openChatEnvConsumed || !isMounted()) return;
    if (!OpenChatEnv.enabled) {
      _openChatEnvConsumed = true;
      return;
    }
    late final CharacterRepository repo;
    try {
      repo = Provider.of<CharacterRepository>(context, listen: false);
    } catch (_) {
      return;
    }
    if (repo.isLoading) return;
    final character = OpenChatEnv.findOneToOneCard(repo.characters, name: OpenChatEnv.name);
    if (character == null) {
      if (repo.characters.isEmpty) return;
      _openChatEnvConsumed = true;
      debugPrint(
        '[Home] OPEN_CHAT=${OpenChatEnv.name}: no 1:1 CharacterCard '
        'with that exact name',
      );
      return;
    }
    _openChatEnvConsumed = true;
    _openChatSkippingPicker(character);
  }

  Future<void> _openChatSkippingPicker(CharacterCard character) async {
    if (_openingChat || !isMounted()) return;
    _openingChat = true;
    try {
      final chatService = Provider.of<ChatService>(context, listen: false);
      if (!await chatService.hasMultipleSavedSessions(character)) {
        await _pushChatWhile(chatService.setActiveCharacter(character));
        return;
      }
      final charId = character.dbId ?? character.stableGroupId;
      final sessions = await chatService.getSessionsForId(charId);
      if (!isMounted()) return;
      final selectedId = OpenChatEnv.mostRecentSessionId(sessions);
      if (selectedId != null && sessions.length > 1) {
        chatService.beginSessionLoad();
        await _pushChatWhile(() async {
          try {
            await chatService.setActiveCharacter(character);
            await chatService.loadSession(selectedId);
          } finally {
            chatService.endSessionLoad();
          }
        }());
      } else {
        await _pushChatWhile(chatService.setActiveCharacter(character));
      }
    } finally {
      _openingChat = false;
    }
  }

  Future<void> tapCharacter(CharacterCard character) async {
    if (_openingChat || !isMounted()) return;
    _openingChat = true;
    try {
      final chatService = Provider.of<ChatService>(context, listen: false);
      if (!await chatService.hasMultipleSavedSessions(character)) {
        await _pushChatWhile(chatService.setActiveCharacter(character));
        return;
      }
      final charId = character.dbId ?? character.stableGroupId;
      final sessions = await chatService.getSessionsForId(charId);

      if (!isMounted()) return;

      if (sessions.length > 1) {
        final selectedId = await showSessionPickerDialog(context, chatService, charId, character.name);
        if (selectedId == null || !isMounted()) return;
        chatService.beginSessionLoad();
        await _pushChatWhile(() async {
          try {
            await chatService.setActiveCharacter(character);
            if (selectedId != '__new__') {
              await chatService.loadSession(selectedId);
            } else {
              await chatService.startNewChat();
            }
          } finally {
            chatService.endSessionLoad();
          }
        }());
      } else {
        await _pushChatWhile(chatService.setActiveCharacter(character));
      }
    } finally {
      _openingChat = false;
    }
  }

  Future<void> tapGroup(GroupChat group) async {
    if (_openingChat || !isMounted()) return;
    _openingChat = true;
    try {
      final chatService = Provider.of<ChatService>(context, listen: false);
      final groupRepo = Provider.of<GroupChatRepository>(context, listen: false);
      final groupId = 'group_${group.id}';
      final sessions = await chatService.getSessionsForId(groupId);

      if (!isMounted()) return;

      if (sessions.length > 1) {
        final selectedId = await showSessionPickerDialog(context, chatService, groupId, group.name);
        if (selectedId == null || !isMounted()) return;
        chatService.beginSessionLoad();
        await _pushChatWhile(() async {
          try {
            await chatService.setActiveGroup(group, groupRepo: groupRepo);
            if (selectedId != '__new__') {
              await chatService.loadSession(selectedId);
            } else {
              await chatService.startNewChat();
            }
          } finally {
            chatService.endSessionLoad();
          }
        }());
      } else {
        await _pushChatWhile(chatService.setActiveGroup(group, groupRepo: groupRepo));
      }
    } finally {
      _openingChat = false;
    }
  }

  Future<void> startNewChatWith({CharacterCard? character, GroupChat? group}) async {
    if (_openingChat || !isMounted()) return;
    _openingChat = true;
    try {
      final subject = character?.name ?? group?.name ?? '';
      final personaId = await showPersonaPickerDialog(context, subject: subject);
      if (personaId == null || !isMounted()) return;

      final chatService = Provider.of<ChatService>(context, listen: false);
      await _pushChatWhile(
        chatService.startFreshChatWith(
          character: character,
          group: group,
          groupRepo: group == null ? null : Provider.of<GroupChatRepository>(context, listen: false),
          personaId: personaId,
        ),
      );
    } finally {
      _openingChat = false;
    }
  }

  Future<void> showChatHistory({CharacterCard? character, GroupChat? group}) async {
    if (!isMounted()) return;
    final chatService = Provider.of<ChatService>(context, listen: false);
    final ownerId = character != null ? (character.dbId ?? character.stableGroupId) : 'group_${group!.id}';
    await showChatHistoryDialog(
      context: context,
      chatService: chatService,
      loadSessions: () => chatService.getSessionsForId(ownerId),
      startReplacement: false,
      closeOnDeleteCurrent: false,
      onNewChat: () => startNewChatWith(character: character, group: group),
      onOpen: (sessionId) => _openHistorySession(sessionId: sessionId, character: character, group: group),
    );
  }

  Future<void> _openHistorySession({required String sessionId, CharacterCard? character, GroupChat? group}) async {
    if (_openingChat || !isMounted()) return;
    _openingChat = true;
    try {
      final chatService = Provider.of<ChatService>(context, listen: false);
      final groupRepo = group == null ? null : Provider.of<GroupChatRepository>(context, listen: false);
      chatService.beginSessionLoad();
      await _pushChatWhile(() async {
        try {
          if (character != null) {
            await chatService.setActiveCharacter(character);
          } else {
            await chatService.setActiveGroup(group!, groupRepo: groupRepo!);
          }
          await chatService.loadSession(sessionId);
        } finally {
          chatService.endSessionLoad();
        }
      }());
    } finally {
      _openingChat = false;
    }
  }
}
