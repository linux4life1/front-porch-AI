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
// Sidebar shell for ChatPage: the right-sidebar frame and its section order,
// the participant roster, and the Director controls; plus the transcript
// anchors the sidebar's journal receipts jump to. The portrait and Main
// Settings blocks live in chat_page.sidebar_widgets.dart.

import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/storage/settings/ui_settings.dart';
import 'package:front_porch_ai/ui/chat_components/chat_components.dart';
import 'package:front_porch_ai/ui/chat_components/sidebar/character_state/presence_word.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/warm_dialog.dart';
import 'package:front_porch_ai/ui/pages/chat_page.scene_dialogs.dart';
import 'package:front_porch_ai/ui/pages/chat_page.sidebar_widgets.dart';
import 'package:front_porch_ai/ui/pages/chat_page.speakers.dart';

typedef EditCharacterLauncher = Future<void> Function(CharacterCard character, {bool ensureRelationshipVisible});

class ChatTranscriptAnchors {
  final Map<ChatMessage, GlobalKey> _bubbleKeys = HashMap.identity();

  String? _bubbleKeysSessionId;

  ChatMessage? jumpFlash;

  bool syncSession(String? sessionId) {
    if (_bubbleKeysSessionId == sessionId) return false;
    _bubbleKeys.clear();
    _bubbleKeysSessionId = sessionId;
    return true;
  }

  GlobalKey keyFor(ChatMessage m) => _bubbleKeys.putIfAbsent(m, GlobalKey.new);

  GlobalKey? keyOf(ChatMessage m) => _bubbleKeys[m];

  Future<void> jumpTo(
    int position, {
    required List<ChatMessage> messages,
    required TranscriptWindow window,
    required ScrollController controller,
    required void Function(VoidCallback fn) update,
    required ValueGetter<bool> isMounted,
    double alignment = 0.0,
  }) async {
    if (position < 0 || position >= messages.length) return;
    final target = messages[position];
    window.revealAround(position, messages.length);
    update(() {});
    await WidgetsBinding.instance.endOfFrame;
    await jumpToMessage(
      controller: controller,
      messages: messages,
      target: target,
      builtStart: window.start,
      builtEnd: window.end,
      alignment: alignment,
      keyOf: keyOf,
    );
    if (!isMounted()) return;
    update(() => jumpFlash = target);
    Future.delayed(const Duration(milliseconds: 1800), () {
      if (isMounted() && identical(jumpFlash, target)) {
        update(() => jumpFlash = null);
      }
    });
  }
}

class ChatRightSidebar extends StatelessWidget {
  const ChatRightSidebar({
    super.key,
    required this.chatService,
    required this.focusedParticipantId,
    required this.onFocusParticipant,
    required this.sidebarWidth,
    required this.resolveCharImage,
    required this.draft,
    required this.onJumpToMessage,
    required this.onEditCharacter,
    required this.onAvatarsChanged,
  });

  final ChatService chatService;

  final String? focusedParticipantId;
  final ValueChanged<String> onFocusParticipant;
  final double sidebarWidth;
  final File Function(String imagePath) resolveCharImage;

  final TextEditingController draft;
  final ValueChanged<int> onJumpToMessage;
  final EditCharacterLauncher onEditCharacter;

  final VoidCallback onAvatarsChanged;

  @override
  Widget build(BuildContext context) {
    final focused = focusedChatParticipant(chatService, focusedParticipantId);
    if (focused == null) return const SizedBox.shrink();
    final character = focused.card;
    final isGroup = chatService.isGroupMode;
    final cast = chatService.cast;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        border: Border(left: BorderSide(color: AppColors.borderOf(context).withValues(alpha: 0.35))),
      ),
      child: Column(
        children: [
          MoodPortraitFrame(
            chat: chatService,
            character: character,
            isGroup: isGroup,
            child: ChatSidebarPortrait(
              character: character,
              isGroup: isGroup,
              sidebarWidth: sidebarWidth,
              resolveCharImage: resolveCharImage,
            ),
          ),
          ChatSidebarMainSettings(
            chatService: chatService,
            character: character,
            isGroup: isGroup,
            onEditCharacter: (card) => onEditCharacter(card),
            onAvatarsChanged: onAvatarsChanged,
          ),

          const _SidebarLayoutPills(),

          if (cast.length > 1)
            _ParticipantRoster(
              chatService: chatService,
              cast: cast,
              focused: focused,
              resolveCharImage: resolveCharImage,
              onFocus: onFocusParticipant,
            ),

          Expanded(
            child: SidebarBody(
              chatService: chatService,
              focused: focused,
              onSpinRequested: () =>
                  showChanceTimeOverlay(context, memberName: chatService.isGroupMode ? focused.name : null),
              onJumpToMessage: onJumpToMessage,
              resolveCharImage: resolveCharImage,
              draft: draft,
              onOpenEditFromEnv: () {
                unawaited(onEditCharacter(character, ensureRelationshipVisible: true));
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ParticipantRoster extends StatelessWidget {
  const _ParticipantRoster({
    required this.chatService,
    required this.cast,
    required this.focused,
    required this.resolveCharImage,
    required this.onFocus,
  });

  final ChatService chatService;
  final List<ChatParticipant> cast;
  final ChatParticipant focused;
  final File Function(String imagePath) resolveCharImage;
  final ValueChanged<String> onFocus;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(listenable: chatService, builder: (context, _) => _roster(context));
  }

  Widget _roster(BuildContext context) {
    final hasLite = cast.any((p) => p.isLite);
    PresenceWhere? presenceOf(ChatParticipant p) =>
        chatService.isGroupMode && !p.isHost ? chatService.groupMemberPresence(p.id) : null;
    return Container(
      height: (hasLite ? 110 : 100) + 12,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.borderOf(context).withValues(alpha: 0.35))),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: cast.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final p = cast[i];
          final path = p.card.imagePath;
          final img = (path != null && path.isNotEmpty) ? resolveCharImage(path) : null;
          final queued = chatService.queuedSpeaker?.name == p.name;
          final turnBusy = chatService.isTurnBusy;
          return CastRosterChip(
            name: p.name,
            color: groupCharacterColor(i),
            isFocused: p.id == focused.id,
            isLite: p.isLite,
            imageFile: img,
            promoteEnabled: !chatService.isGenerating,
            presence: presenceOf(p),
            chaosOn: chatService.isGroupMode && !p.isLite && chatService.chaosSwitchFor(p.id),
            onSetAway: turnBusy ? null : (away) => unawaited(chatService.setGroupMemberAway(p.id, away: away)),
            onQueue: () {
              if (queued) {
                chatService.clearQueuedSpeaker();
              } else {
                chatService.queueSpeaker(p.card);
              }
            },
            queued: queued,
            onFocus: () => onFocus(p.id),
            onPromote: p.isLite
                ? () {
                    if (chatService.isGroupMode) {
                      unawaited(chatService.promoteGuestToFull(p.card));
                    } else {
                      unawaited(chatService.joinFull(p.card));
                    }
                  }
                : null,
          );
        },
      ),
    );
  }
}

class _SidebarLayoutPills extends StatelessWidget {
  const _SidebarLayoutPills();

  @override
  Widget build(BuildContext context) {
    final ui = Provider.of<StorageService>(context).uiSettings;
    final locked = ui.sidebarLayoutLocked;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 2),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _LayoutPill(
              icon: Icons.restart_alt,
              label: 'Reset to default',
              tooltip: 'Restore the shipped sidebar order',
              onTap: () => _confirmReset(context, ui),
            ),
            _LayoutPill(
              icon: locked ? Icons.lock : Icons.lock_open,
              label: locked ? 'Layout locked' : 'Lock layout',
              tooltip: locked ? 'Allow dragging the sidebar again' : 'Stop the sidebar from being dragged by accident',
              active: locked,
              onTap: () => unawaited(ui.setSidebarLayoutLocked(!locked)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmReset(BuildContext context, UiSettings ui) async {
    final yes = await showWarmDialog<bool>(
      context,
      title: 'Reset sidebar to default?',
      icon: Icons.restart_alt,
      accent: AppColors.porchAmberOf(context),
      content: const WarmDialogText(
        'Your sidebar order is shared by all chats. Resetting puts every '
        'section and accordion leaf back in the order the app shipped with, '
        'and the arrangement you set is lost.',
      ),
      actions: [
        Builder(builder: (ctx) => warmDialogCancel(ctx, label: 'Keep mine', value: false)),
        Builder(
          builder: (ctx) => warmDialogConfirm(ctx, label: 'Reset', onPressed: () => Navigator.of(ctx).pop(true)),
        ),
      ],
    );
    if (yes == true) await ui.resetSidebarLayout();
  }
}

class _LayoutPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;

  const _LayoutPill({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.porchAmberOf(context);
    final color = active ? accent : AppColors.textSecondary(context);
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: active ? accent.withValues(alpha: 0.14) : AppColors.surfaceContainerOf(context),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: active ? accent : AppColors.borderOf(context)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: color),
              const SizedBox(width: 5),
              Text(label, style: TextStyle(fontSize: 10, color: color)),
            ],
          ),
        ),
      ),
    );
  }
}
