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
// The two big blocks of the ChatPage right sidebar: the focused character's
// portrait (expressions / gallery face ring / chevrons) and the Main Settings
// popup, plus the in-chat character editor dialog.

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/utils/utils.dart';
import 'package:front_porch_ai/ui/chat_components/chat_components.dart';
import 'package:front_porch_ai/ui/dialogs/dialogs.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/dialogs/avatar_gallery/avatar_gallery_controller.dart';
import 'package:front_porch_ai/ui/dialogs/avatar_gallery/avatar_gallery_dialog.dart';
import 'package:front_porch_ai/ui/pages/chat_page.main_settings_items.dart';
import 'package:front_porch_ai/ui/pages/chat_page.session_dialogs.dart' show showGroupSettings;
import 'package:front_porch_ai/ui/pages/edit_character_page.dart';
import 'package:front_porch_ai/ui/pages/edit_character_page/edit_character_page.dart' show groupMemberModeOfChat;
import 'package:front_porch_ai/ui/pages/home/open_section_env.dart';
import 'package:front_porch_ai/services/avatar_gallery.dart';

class ChatSidebarPortrait extends StatelessWidget {
  const ChatSidebarPortrait({
    super.key,
    required this.character,
    required this.isGroup,
    required this.sidebarWidth,
    required this.resolveCharImage,
  });

  final CharacterCard character;
  final bool isGroup;
  final double sidebarWidth;
  final File Function(String imagePath) resolveCharImage;

  @override
  Widget build(BuildContext context) {
    return ChatTurnBuilder(
      builder: (context, chat) {
        final storage = Provider.of<StorageService>(context, listen: false);
        final isExpressionEnabled = storage.expressionSettings.expressionEnabled;
        final expressionAvatars = expressionsFrom(character.avatarImages);
        final hasAvatars = expressionAvatars.isNotEmpty;

        File? expressionFile;
        String? expressionKey;
        String? expressionEmoji;

        if (isExpressionEnabled && hasAvatars && !chat.isEvaluatingRealism) {
          final avatar = chat.resolveExpressionAvatar(
            character,
            rerollIfSame: storage.expressionSettings.expressionRerollSame,
          );
          if (avatar != null) {
            final avatarDir = storage.characterAvatarDir(character.name);
            expressionFile = File('${avatarDir.path}/${avatar.filename}');
            expressionKey = avatar.id;
            final label = chat.expressionLabelFor(character);
            expressionEmoji = label != null ? EmotionLabels.emoji[label] : null;
          }
        }

        File? displayFile;
        Widget? fallbackWidget;

        // library character): in a group the focused member card has a null
        List<String> faceRing = const [];
        int facePosition = 0;
        int faceTotal = 0;
        String? lookKey;
        bool showLookChevrons = false;

        if (expressionFile != null) {
          displayFile = expressionFile;
        } else if (isExpressionEnabled && hasAvatars) {
          final fallback = storage.expressionSettings.expressionFallback;
          if (fallback == 'none') {
            return const SizedBox.shrink();
          } else if (fallback == 'emoji') {
            final label = chat.expressionLabelFor(character) ?? 'neutral';
            final emoji = EmotionLabels.emoji[label] ?? '🎭';
            fallbackWidget = Center(
              child: Text(emoji, style: TextStyle(fontSize: sidebarWidth * 0.5)),
            );
          } else if (fallback == 'prime') {
            final primeAvatar = expressionAvatars.where((a) => a.displayOrder + 1 == character.primeAvatarIndex).isEmpty
                ? expressionAvatars.first
                : expressionAvatars.firstWhere((a) => a.displayOrder + 1 == character.primeAvatarIndex);
            final avatarDir = storage.characterAvatarDir(character.name);
            displayFile = File('${avatarDir.path}/${primeAvatar.filename}');
            expressionKey = primeAvatar.id;
          } else {
            final neutralAvatar = expressionAvatars.where((a) => a.label?.toLowerCase() == 'neutral').toList();
            if (neutralAvatar.isNotEmpty) {
              final avatarDir = storage.characterAvatarDir(character.name);
              displayFile = File('${avatarDir.path}/${neutralAvatar.first.filename}');
              expressionKey = neutralAvatar.first.id;
              expressionEmoji = EmotionLabels.emoji['neutral'];
            }
            if (displayFile == null && character.imagePath != null && character.imagePath!.isNotEmpty) {
              displayFile = resolveCharImage(character.imagePath!);
            }
          }
        } else {
          final libraryCard = isGroup ? (chat.originLibraryCardFor(character) ?? character) : character;
          lookKey = libraryCard.dbId;
          if (lookKey != null && lookKey.isNotEmpty) {
            final allImages = libraryCard.avatarImages ?? const <AvatarImage>[];
            final favId = libraryCard.frontPorchExtensions?.favoriteAvatarId;
            AvatarImage? favorite;
            if (favId != null) {
              for (final a in allImages) {
                if (a.id == favId) {
                  favorite = a;
                  break;
                }
              }
            }
            faceRing = buildFaceRing(
              looks: looksFrom(allImages),
              hasImagePath: character.imagePath != null && character.imagePath!.isNotEmpty,
              favorite: favorite,
            );
            final faceDisplay = resolveFaceDisplay(
              ring: faceRing,
              allImages: allImages,
              selectedFaceId: chat.selectedLookFor(lookKey),
            );
            showLookChevrons = faceDisplay.showChevrons;
            facePosition = faceDisplay.position;
            faceTotal = faceDisplay.total;
            if (faceDisplay.image != null) {
              displayFile = faceDisplay.image!.resolveFile(storage.characterBaseDir(libraryCard.name).path);
              expressionKey = 'face_${faceDisplay.image!.id}';
            } else if (character.imagePath != null && character.imagePath!.isNotEmpty) {
              displayFile = resolveCharImage(character.imagePath!);
            }
          } else if (character.imagePath != null && character.imagePath!.isNotEmpty) {
            displayFile = resolveCharImage(character.imagePath!);
          }
        }

        if (fallbackWidget != null) return fallbackWidget;
        if (displayFile == null) return const SizedBox.shrink();

        final avatarLocked = character.frontPorchExtensions?.avatarLocked ?? false;
        final avatarSize = avatarLocked ? sidebarWidth.clamp(0, 300).toDouble() : sidebarWidth;

        return CharacterPortrait(
          file: displayFile,
          size: avatarSize,
          imageKey: '${expressionKey ?? 'default'}:${context.watch<CharacterRepository>().coverEpoch}',
          alignEnd: avatarLocked && sidebarWidth > 300,
          overlays: [
            if (expressionEmoji != null)
              Positioned(
                bottom: 4,
                right: 4,
                child: EmojiBurst(
                  emoji: expressionEmoji,
                  enabled: storage.expressionSettings.expressionEmojiBurst,
                  generating: chat.isGenerating,
                  size: storage.expressionSettings.expressionEmojiBurstSize,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: InkColors.dimOf(context, 0.7, 0.45),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [Text(expressionEmoji, style: const TextStyle(fontSize: 12))],
                    ),
                  ),
                ),
              ),
            if (showLookChevrons && lookKey != null)
              Positioned.fill(
                child: LookChevronBar(
                  position: facePosition,
                  total: faceTotal,
                  onFlip: (delta) => chat.setLookForCharacter(
                    lookKey!,
                    flipFace(
                      faceRing,
                      chat.selectedLookFor(lookKey) ?? (faceRing.isEmpty ? null : faceRing.first),
                      delta,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

Future<void> showEditCharacterDialog(
  BuildContext context,
  CharacterCard character, {
  bool ensureRelationshipVisible = false,
}) async {
  final chatService = Provider.of<ChatService>(context, listen: false);
  // library writer, which rewrote the PNG, matched no library row and
  final member = isOpenGroupMember(chatService, character);
  final db = member ? liveDatabase(context) : null;
  final afterglowBefore = character.frontPorchExtensions?.afterglowEnabled ?? true;
  final mode = member ? groupMemberModeOfChat(context, chatService, character) : null;
  final opened = showDialog<void>(
    context: context,
    builder: (dialogCtx) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 780,
        height: MediaQuery.of(dialogCtx).size.height - 96,
        child: EditCharacterPage(
          character: character,
          member: mode,
          onSaveOverride: db == null ? null : (card) => saveGroupMemberCard(db, card),
          onSaved: (saved) async {
            chatService.refreshActiveCharacterCard(saved);
            if (member) {
              await settleMemberAfterglow(chatService, saved, afterglowBefore);
            }
          },
        ),
      ),
    ),
  );
  if (ensureRelationshipVisible) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        OpenSectionEnv.ensureRelationshipHeaderVisible(context);
      });
    });
  }
  await opened;
}

class ChatSidebarMainSettings extends StatelessWidget {
  const ChatSidebarMainSettings({
    super.key,
    required this.chatService,
    required this.character,
    required this.isGroup,
    required this.onEditCharacter,
    required this.onAvatarsChanged,
  });

  final ChatService chatService;
  final CharacterCard character;
  final bool isGroup;
  final Future<void> Function(CharacterCard character) onEditCharacter;

  final VoidCallback onAvatarsChanged;

  @override
  Widget build(BuildContext context) {
    return ChatMainSettingsButton(
      onSelected: (value) async {
        switch (value) {
          case 'edit_character':
            await onEditCharacter(character);
            break;
          case 'expressions':
            final storage = Provider.of<StorageService>(context, listen: false);
            final repo = Provider.of<CharacterRepository>(context, listen: false);
            final exprTarget = isGroup ? (chatService.originLibraryCardFor(character) ?? character) : character;
            await showAvatarGallery(
              context: context,
              character: exprTarget,
              repository: repo,
              storage: storage,
              mode: WardrobeMode.inChat,
              chatService: chatService,
            );
            if (!identical(exprTarget, character)) {
              character.avatarImages = exprTarget.avatarImages == null
                  ? null
                  : List<AvatarImage>.from(exprTarget.avatarImages!);
              character.primeAvatarIndex = exprTarget.primeAvatarIndex;
            }
            onAvatarsChanged();
            break;
          case 'ui':
            showDialog(
              context: context,
              builder: (context) => UiSettingsDialog(character: character),
            );
            break;
          case 'chat':
            showDialog(context: context, builder: (context) => const ChatSettingsDialog());
            break;
          case 'model':
            showDialog(context: context, builder: (context) => const ModelSettingsDialog());
            break;
          case 'tts':
            showDialog(context: context, builder: (context) => const TtsSettingsDialog());
            break;
          case 'group_settings':
            await showGroupSettings(context, chatService);
            break;
        }
      },
      items: mainSettingsItems(isGroup: isGroup),
    );
  }
}
