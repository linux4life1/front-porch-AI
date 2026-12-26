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

import 'package:front_porch_ai/models/zonos_accent.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/scenario_turn.dart';
import 'package:front_porch_ai/ui/dialogs/cast_voices.dart';
import 'package:front_porch_ai/services/persona/persona.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/storage/settings/user_bubble_dialogue.dart';
import 'package:front_porch_ai/ui/chat_components/chat_find_controller.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';

import 'message_copy_button.dart';
import 'theme_border_resolver.dart';
import 'package:front_porch_ai/utils/utils.dart';

class MessageBubbleHeader extends StatelessWidget {
  const MessageBubbleHeader({
    super.key,
    required this.message,
    required this.index,
    required this.chatService,
    required this.senderColor,
    required this.character,
    required this.theme,
    required this.storage,
    required this.isDirectorNote,
    required this.onInspectPrompt,
    required this.onOtherWords,
    required this.onEdit,
    required this.onFork,
    required this.onDelete,
  });

  final ChatMessage message;
  final int index;

  final ChatService? chatService;
  final Color? senderColor;
  final CharacterCard? character;
  final ResolvedThemeData theme;
  final StorageService? storage;
  final bool isDirectorNote;
  final VoidCallback onInspectPrompt;
  final VoidCallback onOtherWords;
  final VoidCallback onEdit;
  final VoidCallback onFork;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final mirrored = message.isUser && !isDirectorNote && (storage?.realismSettings.userMessagesOnRight ?? false);
    return Row(
      mainAxisSize: MainAxisSize.min,
      textDirection: mirrored ? TextDirection.rtl : null,
      children: [
        if (isDirectorNote) ...[
          Icon(Icons.movie_creation, size: 14, color: ChatColors.directorOf(context)),
          const SizedBox(width: 6),
          Text(
            'Director',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: ChatColors.directorOf(context), fontStyle: FontStyle.italic),
          ),
          const Spacer(),
        ] else ...[
          Builder(
            builder: (context) {
              final chatService = this.chatService;
              final nameStyle = TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12,
                color:
                    senderColor ??
                    theme.accent ??
                    (message.isUser
                        ? storage?.uiSettings.userBubbleDialogueColorFor(character, themePreset: theme.preset, themeOverrides: theme.overrides)
                        : storage?.uiSettings.getDialogueColor(character)) ??
                    AppColors.textPrimary(context),
              );
              final findState = FindHighlightScope.maybeOf(context)?.leafStateFor(message);
              final senderSpans = FindLeafSplit(findState, AppColors.porchHoneyOf(context), senderRegion: true).expand(message.sender, nameStyle);
              final single = senderSpans.length == 1 && senderSpans.single.text == message.sender && senderSpans.single.style == nameStyle;
              final nameWidget = single ? Text(message.sender, style: nameStyle) : Text.rich(TextSpan(children: senderSpans));
              if (chatService != null && chatService.isGroupMode && !message.isUser) {
                if (chatService.observerMode) {
                  final speaker = resolveGroupSpeakerForMessage(
                    chatService.groupCharacters,
                    message,
                  );
                  if (chatService.cast.any(
                    (p) => identical(p.card, speaker) && !p.canQueue,
                  )) {
                    return nameWidget;
                  }
                }
                return GestureDetector(
                  onTap: () {
                    final ch = resolveGroupSpeakerForMessage(chatService.groupCharacters, message);
                    if (ch != null) {
                      chatService.queueSpeaker(ch);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            identical(chatService.queuedSpeaker, ch)
                                ? '${message.sender} will respond next' : '${message.sender} left the cast mid-turn',
                          ),
                          duration: const Duration(seconds: 1),
                          backgroundColor: senderColor ?? AppColors.porchAmberOf(context),
                        ),
                      );
                    }
                  },
                  child: MouseRegion(cursor: SystemMouseCursors.click, child: nameWidget),
                );
              }
              return nameWidget;
            },
          ),
          const Spacer(),
        ],
        if (chatService != null && message.isScenarioProse) CastMessageButton(chat: chatService!, message: message),
        if (chatService != null && !message.isUser && message.sender != 'System' && !isDirectorNote)
          Consumer2<TtsService, StorageService>(
            builder: (context, tts, storage, _) {
              if (!storage.ttsSettings.ttsEnabled) {
                return const SizedBox.shrink();
              }
              final msgId = 'msg_$index';
              final isThisMsg = tts.currentMessageId == msgId;
              final isGeneratingThis = isThisMsg && tts.isGenerating;
              final isSpeakingThis = isThisMsg && tts.isSpeaking && !tts.isGenerating;

              return Padding(
                padding: const EdgeInsets.only(right: 4),
                child: isGeneratingThis
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          InkWell(
                            onTap: () => tts.stop(),
                            borderRadius: BorderRadius.circular(10),
                            child: Padding(
                              padding: EdgeInsets.all(2),
                              child: Icon(Icons.stop_circle, size: 16, color: StatusColors.dangerOf(context)),
                            ),
                          ),
                          const SizedBox(width: 2),
                          SizedBox(
                            width: 28,
                            height: 28,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    value: tts.generationProgress > 0 ? tts.generationProgress : null,
                                    strokeWidth: 2,
                                    color: AppColors.porchAmberOf(context),
                                  ),
                                ),
                                if (tts.generationProgress > 0)
                                  Text('${(tts.generationProgress * 100).toInt()}', style: TextStyle(color: AppColors.textSecondary(context), fontSize: 7)),
                              ],
                            ),
                          ),
                        ],
                      )
                    : IconButton(
                        icon: Icon(
                          isSpeakingThis ? Icons.stop_circle : Icons.volume_up,
                          size: 16,
                          color: isSpeakingThis ? StatusColors.warningOf(context) : AppColors.textTertiary(context),
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        tooltip: isSpeakingThis ? 'Stop speaking' : 'Speak message',
                        onPressed: () {
                          if (isSpeakingThis) {
                            tts.stop();
                          } else {
                            final chatService = Provider.of<ChatService>(context, listen: false);
                            final group = chatService.activeGroup != null ? chatService.groupCharacters : null;
                            final host = chatService.activeCharacter;
                            final guests = chatService.sceneGuestCards;
                            final turn = ScenarioTurn(chatService.sessionStore, message, guests);
                            if (message.isScenarioProse && !turn.cast.empty) {
                              turn.play(tts, msgId);
                            } else if (storage.ttsSettings.ttsEngine == zonosEngineId) {
                              final speaker = zonosSpeakerForMessage(message, groupCast: group, host: host, sceneGuests: guests);
                              tts.speakCharacter(message.displayText, voiceKey: speaker?.ttsVoice, accent: speaker?.zonosAccent, messageId: msgId);
                            } else {
                              final voice = ttsVoiceForMessage(message, groupCast: group, host: host, sceneGuests: guests);
                              tts.speak(message.displayText, voiceKey: voice, messageId: msgId);
                            }
                          }
                        },
                      ),
              );
            },
          ),
        if (chatService != null && !message.isUser && message.activeMetadata?[kReplyContextKey] is Map) ...[
          IconButton(
            icon: Icon(Icons.analytics_outlined, size: 16, color: theme.accent ?? AppColors.textTertiary(context)),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            tooltip: 'Inspect prompt',
            onPressed: onInspectPrompt,
          ),
          const SizedBox(width: 8),
        ],
        if (chatService != null && !message.isUser && message.activeMetadata?[kTokenAltsKey] is List) ...[
          IconButton(
            icon: Icon(Icons.alt_route, size: 16, color: theme.accent ?? AppColors.textTertiary(context)),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            tooltip: 'Other words',
            onPressed: onOtherWords,
          ),
          const SizedBox(width: 8),
        ],
        if (chatService != null && messageHasCopyableText(message.text)) ...[
          MessageCopyButton(text: message.text, color: theme.accent ?? AppColors.textTertiary(context)),
          const SizedBox(width: 8),
        ],
        if (chatService != null && message.sender != 'System')
          IconButton(
            icon: Icon(Icons.edit_outlined, size: 16, color: theme.accent ?? AppColors.textTertiary(context)),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            tooltip: 'Edit message',
            onPressed: onEdit,
          ),
        if (chatService != null && message.sender != 'System') const SizedBox(width: 8),
        if (chatService != null && message.sender != 'System')
          IconButton(
            icon: Icon(Icons.call_split, size: 16, color: theme.accent ?? AppColors.textTertiary(context)),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            tooltip: 'Fork from here',
            onPressed: onFork,
          ),
        if (chatService != null && message.sender != 'System') const SizedBox(width: 8),
        if (chatService != null)
          IconButton(
            icon: Icon(Icons.delete_outline, size: 16, color: theme.accent ?? AppColors.textTertiary(context)),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: onDelete,
          ),
      ],
    );
  }
}

class MessageBubbleAvatar extends StatelessWidget {
  const MessageBubbleAvatar({super.key, required this.message, required this.index, required this.characterImage, required this.chatService});

  final ChatMessage message;
  final int index;
  final File? characterImage;

  final ChatService? chatService;

  @override
  Widget build(BuildContext context) {
    final chat = chatService;
    final boundToChat = chat != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!message.isUser)
          CircleAvatar(
            radius: 16,
            backgroundColor: AppColors.surfaceContainerOf(context),
            child: RealPortrait(
              file: characterImage,
              portrait: (_, file) => ClipOval(
                child: Image.file(
                  file,
                  width: 32,
                  height: 32,
                  cacheWidth: kPortraitAvatarDecodeWidth,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Icon(Icons.person, color: AppColors.iconSecondary(context)),
                ),
              ),
              noPortrait: (_) => Icon(Icons.person, color: AppColors.iconSecondary(context)),
            ),
          )
        else if (boundToChat)
          Consumer<UserPersonaService>(
            builder: (context, service, _) {
              final persona = personaForUserMessage(
                personas: service.personas,
                current: service.persona,
                sender: message.sender,
                stampedId: message.activeMetadata?[kUserPersonaIdMeta],
              );
              if (persona?.avatarPath != null) {
                return CircleAvatar(backgroundImage: portraitAvatarImage(File(persona!.avatarPath!)), radius: 16);
              }
              return const CircleAvatar(
                backgroundColor: ChatColors.avatarFallback,
                radius: 16,
                child: Icon(Icons.person, color: InkColors.onImage),
              );
            },
          )
        else
          CircleAvatar(
            radius: 16,
            backgroundColor: AppColors.porchAmberOf(context),
            child: Icon(Icons.person, color: AppColors.onAccentOf(context)),
          ),
        if (chat != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '#${chat.historyBasePosition + index + 1}',
              key: const Key('message-number'),
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.textTertiary(context)),
            ),
          ),
      ],
    );
  }
}
