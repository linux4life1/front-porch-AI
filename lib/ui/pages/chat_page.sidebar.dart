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

/// Opens the character editor for a card; the env-driven open also scrolls
/// the Relationship block into view.
typedef EditCharacterLauncher =
    Future<void> Function(
      CharacterCard character, {
      bool ensureRelationshipVisible,
    });

/// The chat page's per-message bubble keys and the tap-to-jump flash.
///
/// The keys used to be `GlobalObjectKey(msg)` — whose identity is the
/// message alone — and a GlobalKey must be unique across the whole app. Two
/// ChatPage routes can be alive in the same frame (a push over a
/// not-yet-disposed page, or the frames of a route transition), and both
/// listen to the same ChatService, so a chat switch had BOTH pages building
/// bubbles for the same message objects: one duplicate-key crash per visible
/// message, then cascading tree corruption (maintainer repro, 2026-08-10).
/// Keys minted per page instance can never collide across pages; the jump
/// looks them up through [keyOf]. Identity map on purpose: message equality
/// is identity everywhere else (list diffing, jump targets, flash).
class ChatTranscriptAnchors {
  final Map<ChatMessage, GlobalKey> _bubbleKeys = HashMap.identity();

  // Prune marker: entries live until the session changes (or the page dies),
  // so a long-lived page can't accumulate every past chat's messages.
  String? _bubbleKeysSessionId;

  /// Journal receipts tap-to-jump: the just-landed-on bubble, briefly tinted.
  ChatMessage? jumpFlash;

  /// Drop every key when [sessionId] is a new chat. Returns whether it was.
  bool syncSession(String? sessionId) {
    if (_bubbleKeysSessionId == sessionId) return false;
    _bubbleKeys.clear();
    _bubbleKeysSessionId = sessionId;
    return true;
  }

  /// This page's key for [m]'s bubble, minted on first build.
  GlobalKey keyFor(ChatMessage m) => _bubbleKeys.putIfAbsent(m, GlobalKey.new);

  /// The key of an already-built bubble, else null.
  GlobalKey? keyOf(ChatMessage m) => _bubbleKeys[m];

  /// Journal receipts tap-to-jump: seek the chat to the message at
  /// [position] (the stored absolute index), then flash the bubble so the
  /// eye finds it. The seek itself lives in message_jump.dart. [update] is
  /// the page's setState; [isMounted] its lifetime.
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
      // This page's own keys. Null for a not-yet-built bubble — the seek
      // treats that as "keep paging"; the itemBuilder mints the key the
      // moment the bubble materializes.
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

/// The chat's right sidebar for the focused cast member: portrait, Main
/// Settings (Group Settings… lives there), roster, then the scrolling
/// section body.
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

  /// The roster pick; null (or gone from the cast) = the first participant.
  final String? focusedParticipantId;
  final ValueChanged<String> onFocusParticipant;
  final double sidebarWidth;
  final File Function(String imagePath) resolveCharImage;

  /// The message box, for sections that read the draft.
  final TextEditingController draft;
  final ValueChanged<int> onJumpToMessage;
  final EditCharacterLauncher onEditCharacter;

  /// The focused card's avatar images were edited in place.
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
        border: Border(
          left: BorderSide(
            color: AppColors.borderOf(context).withValues(alpha: 0.35),
          ),
        ),
      ),
      child: Column(
        children: [
          // Mood on the character: the portrait inside its mood ring.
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

          // ── Sidebar layout controls, pinned under Main Settings and
          //    left-aligned: reset the shipped order, and lock the layout so
          //    a section cannot be dragged by accident. Both are global —
          //    one arrangement for every chat (maintainer, 2026-11-04). ──
          const _SidebarLayoutPills(),

          // ── Participant roster (only when more than one speaker) ──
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
              // PR 5b: in a group the spin belongs to the focused member —
              // the wheel gates on their switch and names them. 1:1 stays
              // the chat's own spin.
              onSpinRequested: () => showChanceTimeOverlay(
                context,
                memberName: chatService.isGroupMode ? focused.name : null,
              ),
              onJumpToMessage: onJumpToMessage,
              resolveCharImage: resolveCharImage,
              draft: draft,
              onOpenEditFromEnv: () {
                unawaited(
                  onEditCharacter(character, ensureRelationshipVisible: true),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Horizontal roster of all cast participants. Tapping one focuses its
/// per-character sidebar sections; the Next pill queues it for the next
/// turn (tap again to cancel) — no hidden gestures. Shown only when more
/// than one speaker is present (1:1 + guests, or a group). Lite guests keep
/// Promote here — this is the only Promote chrome; the GUEST label is gone,
/// the Promote button already says "lite".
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
    // Away / Back and the turn-busy gate change without the cast changing.
    return ListenableBuilder(
      listenable: chatService,
      builder: (context, _) => _roster(context),
    );
  }

  Widget _roster(BuildContext context) {
    final hasLite = cast.any((p) => p.isLite);
    // Group members only, full or lite (the web's rule): With you / Away /
    // At work ride the chip as an honest status word; the toggle lives in
    // the menu. A lite member's turn skips on the same hold a full
    // member's does, so the user can send either away.
    PresenceWhere? presenceOf(ChatParticipant p) =>
        chatService.isGroupMode && !p.isHost
        ? chatService.groupMemberPresence(p.id)
        : null;
    // Chip column: avatar 36 + gap 2 + name 14 + status word 14 + Next
    // pill 20 ≈ 86; lite adds Promote (+20) ≈ 106. Container padding (12)
    // on top: 100 full, 110 lite.
    return Container(
      height: (hasLite ? 110 : 100) + 12,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: AppColors.borderOf(context).withValues(alpha: 0.35),
          ),
        ),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: cast.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final p = cast[i];
          final path = p.card.imagePath;
          final img = (path != null && path.isNotEmpty)
              ? resolveCharImage(path)
              : null;
          // Queued state by name: the hold slot keys on name (the manager's
          // match rule), so the pill and the hold can never disagree. In
          // 1:1 the slot is the Scene Guest door's hold — same read.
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
            // PR 5b: the dice rides the face of every member whose own
            // Chaos Mode is on — the cast bar answers "who rolls" at a
            // glance; lite guests never roll.
            chaosOn:
                chatService.isGroupMode &&
                !p.isLite &&
                chatService.chaosSwitchFor(p.id),
            // The same busy read the service refuses on — the Next pill
            // never scripts a turn mid-flight.
            onSetAway: turnBusy
                ? null
                : (away) => unawaited(
                    chatService.setGroupMemberAway(p.id, away: away),
                  ),
            // Queuing holds for the NEXT pick — it fires no turn — so a
            // running turn does not grey the pill (unlike Away, which the
            // service refuses mid-flight). In 1:1 the hold routes the next
            // send like an `@name` would; the host answers by default, so
            // their pill releases the hold rather than arming one.
            onQueue: p.canQueue
                ? () {
                    if (queued) {
                      chatService.clearQueuedSpeaker();
                    } else {
                      chatService.queueSpeaker(p.card);
                    }
                  }
                : null,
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

/// The sidebar's layout pills at the top of the chat sidebar: restore the
/// shipped section order, and lock/unlock the layout. Pinned chrome, never
/// reorderable units.
class _SidebarLayoutPills extends StatelessWidget {
  const _SidebarLayoutPills();

  @override
  Widget build(BuildContext context) {
    // Listening: the lock pill repaints the moment the switch flips, and the
    // body's grips follow through the same notify.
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
              tooltip: locked
                  ? 'Allow dragging the sidebar again'
                  : 'Stop the sidebar from being dragged by accident',
              active: locked,
              onTap: () => unawaited(ui.setSidebarLayoutLocked(!locked)),
            ),
          ],
        ),
      ),
    );
  }

  /// Reset is global — one lost arrangement is lost for every chat — so the
  /// pill asks first. Cancel keeps the current order untouched.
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
      // Pop from inside the dialog so the right route closes.
      actions: [
        Builder(
          builder: (ctx) =>
              warmDialogCancel(ctx, label: 'Keep mine', value: false),
        ),
        Builder(
          builder: (ctx) => warmDialogConfirm(
            ctx,
            label: 'Reset',
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ),
      ],
    );
    if (yes == true) await ui.resetSidebarLayout();
  }
}

/// One small pill in the sidebar's layout row. [active] paints the lock's
/// "on" state in the theme's accent instead of the neutral surface.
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
            color: active
                ? accent.withValues(alpha: 0.14)
                : AppColors.surfaceContainerOf(context),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: active ? accent : AppColors.borderOf(context),
            ),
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
