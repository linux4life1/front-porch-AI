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

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/dialogs/dialogs.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/chat_components/mood/mood_bubble.dart';
import 'package:front_porch_ai/ui/chat_components/mood/mood_look.dart';

import 'message_bubble.actions.dart';
import 'message_bubble.content.dart';
import 'message_bubble.dialogs.dart';
import 'message_bubble.header.dart';
import 'theme_border_resolver.dart';

class MessageBubble extends StatefulWidget {
  final ChatMessage message;
  final File? characterImage;
  final int index;
  final Color? senderColor;
  final bool? externalImagesAllowed;
  final Future<bool> Function()? onRequestImagePermission;
  final CharacterCard? character;
  final ChatService? chatService;

  final bool? isGenerating;

  final bool followStreamingReplies;

  final ChatThemeOverrides? themeOverrides;

  final MoodLook moodLook;
  final bool moodFramed;

  const MessageBubble({
    super.key,
    required this.message,
    this.characterImage,
    required this.index,
    this.senderColor,
    this.externalImagesAllowed,
    this.onRequestImagePermission,
    this.character,
    this.chatService,
    this.isGenerating,
    this.followStreamingReplies = false,
    this.themeOverrides,
    this.moodLook = MoodLook.off,
    this.moodFramed = false,
  });

  @override
  State<MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<MessageBubble> {
  bool _thoughtExpanded = false;
  bool _thoughtPinned = false;

  ChatMessage get message => widget.message;
  File? get characterImage => widget.characterImage;
  int get index => widget.index;
  CharacterCard? get character => widget.character;

  bool get _thoughtOpen {
    if (_thoughtPinned) return _thoughtExpanded;
    if (widget.isGenerating == true && message.hasThinking) return true;
    return _thoughtExpanded;
  }

  void _toggleThought() {
    final next = !_thoughtOpen;
    setState(() {
      _thoughtPinned = true;
      _thoughtExpanded = next;
    });
  }

  Future<void> _openVariantPicker({required String title, required Future<void> Function(int) onSelect}) async {
    final chat = context.read<ChatService>();
    final chosen = await showVariantPickerDialog(context, title: title, variants: chat.variantsForMessage(index));
    if (chosen != null && mounted) await onSelect(chosen);
  }

  void _confirmDelete() => confirmDeleteMessage(context, index);

  bool get hasStorage {
    try {
      Provider.of<StorageService>(context, listen: false);
      return true;
    } on ProviderNotFoundException {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDirectorNote = message.characterId == '__director__';
    final moodFrame = widget.moodFramed && !isDirectorNote
        ? moodBubbleFrame(message: message, character: character, chat: widget.chatService, look: widget.moodLook)
        : null;
    final isChanceTimeNarration = message.activeMetadata?['is_chance_time_narration'] == true;
    StorageService? storage;
    try {
      storage = Provider.of<StorageService>(context);
    } on ProviderNotFoundException {
      storage = null;
    }
    final bubbleOpacity = storage?.uiSettings.bubbleOpacity ?? 0.95;
    final theme = storage == null
        ? ThemeBorderResolver.fallback(
            textColor: AppColors.textPrimary(context),
            borderColor: AppColors.borderOf(context),
            isUser: message.isUser,
            isDirectorNote: isDirectorNote,
            corners: AppCorners.of(context),
          )
        : ThemeBorderResolver.resolve(
            chatService: widget.chatService,
            storage: storage,
            character: character,
            isUser: message.isUser,
            isDirectorNote: isDirectorNote,
            themeOverrides: widget.themeOverrides,
            corners: AppCorners.of(context),
          );
    final boundToChat = widget.chatService != null;

    if (isChanceTimeNarration) {
      return MessageNarrationBanner(
        emoji: '🎰',
        text: message.text.replaceAll('[🎰 CHANCE TIME! ', '').replaceAll(']', ''),
        onDelete: _confirmDelete,
      );
    }
    if (message.isDirectorNarration) {
      return MessageNarrationBanner(emoji: '📜', text: message.text, onDelete: _confirmDelete);
    }
    if (message.activeMetadata?['is_dream'] == true) {
      return MessageNarrationBanner(
        emoji: '🌙',
        text: '${message.sender} dreamt: ${message.text}',
        onDelete: _confirmDelete,
      );
    }

    final mirrored = message.isUser && !isDirectorNote && (storage?.realismSettings.userMessagesOnRight ?? false);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        textDirection: mirrored ? TextDirection.rtl : null,
        mainAxisAlignment: isDirectorNote ? MainAxisAlignment.center : MainAxisAlignment.start,
        children: [
          if (!isDirectorNote) ...[
            MessageBubbleAvatar(
              message: message,
              index: index,
              characterImage: characterImage,
              chatService: widget.chatService,
            ),
            const SizedBox(width: 12),
          ],

          Flexible(
            child: Stack(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDirectorNote
                        ? ChatColors.directorOf(
                            context,
                          ).withValues(alpha: (AppColors.isLight(context) ? 0.12 : 0.1) * bubbleOpacity)
                        : message.isUser
                        ? (storage?.uiSettings
                                  .getUserBubbleColor(
                                    character,
                                    themePreset: theme.preset,
                                    themeOverrides: theme.overrides,
                                  )
                                  .withValues(alpha: bubbleOpacity) ??
                              AppColors.porchAmberOf(context).withValues(alpha: 0.2))
                        : (storage?.uiSettings
                                  .getAiBubbleColor(
                                    character,
                                    themePreset: theme.preset,
                                    themeOverrides: theme.overrides,
                                  )
                                  .withValues(alpha: bubbleOpacity) ??
                              AppColors.cardOf(context)),
                    borderRadius: theme.borderRadius,
                    border: isDirectorNote
                        ? Border.all(
                            color: ChatColors.directorOf(
                              context,
                            ).withValues(alpha: AppColors.isLight(context) ? 0.35 : 0.3),
                          )
                        : moodFrame?.border,
                    boxShadow: moodFrame?.shadow,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MessageBubbleHeader(
                        message: message,
                        index: index,
                        chatService: widget.chatService,
                        senderColor: widget.senderColor,
                        character: character,
                        theme: theme,
                        storage: storage,
                        isDirectorNote: isDirectorNote,
                        onInspectPrompt: () =>
                            showMessageReplyContext(context, chat: widget.chatService, message: message),
                        onOtherWords: () => showMessageTokenAlternatives(
                          context,
                          chat: widget.chatService,
                          message: message,
                          index: index,
                        ),
                        onEdit: () => editMessageViaDialog(context, message: message, index: index),
                        onFork: () => confirmForkMessage(context, index),
                        onDelete: _confirmDelete,
                      ),
                      ...messageBubbleContentChildren(
                        context,
                        widget: widget,
                        theme: theme,
                        thoughtOpen: _thoughtOpen,
                        onToggleThought: _toggleThought,
                        onReprocess: () => showReprocessNeedsDialog(context, index),
                        hasStorage: hasStorage,
                      ),
                      if (boundToChat && index == 0 && !message.isUser)
                        GreetingSwipeRow(index: index, openVariantPicker: _openVariantPicker),
                      if (boundToChat &&
                          !message.isUser &&
                          message.sender != 'System' &&
                          message.activeMetadata?['is_generated_image'] != true)
                        MessageActionRow(message: message, index: index, openVariantPicker: _openVariantPicker),
                      if (boundToChat &&
                          !message.isUser &&
                          message.sender != 'System' &&
                          message.activeMetadata?['is_generated_image'] != true)
                        SuggestActionsColumn(index: index, theme: theme),
                    ],
                  ),
                ),

                if (theme.borderPainter != null)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ClipRRect(
                        borderRadius: theme.borderRadius,
                        child: CustomPaint(painter: theme.borderPainter),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
