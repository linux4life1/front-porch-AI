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
// ChatPage scene dialogs: Chance Time overlay, the /image prompt review, the
// Scene Guest detection/picker flow and exit undo, convert-to-group, and the
// Image Studio launcher.

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/image_prompt/image_prompt.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';
import 'package:front_porch_ai/ui/dialogs/dialogs.dart';
import 'package:front_porch_ai/ui/image_studio/image_studio.dart';

import 'chat_page_scene_location_dialogs.dart';

void showChanceTimeOverlay(BuildContext context, {String? memberName}) {
  showDialog(
    context: context, barrierDismissible: false, builder: (_) => ChanceTimeOverlay(memberName: memberName),
  );
}

class ChatScenePrompts {
  ChatScenePrompts({required this.coverFor});

  final File? Function(ChatService chat, CharacterCard card) coverFor;

  bool _showingGuestDetection = false;
  bool _showingPlaceMove = false;
  bool _showingPlaceMint = false;
  bool _showingGuestPicker = false;
  bool _showingImageReview = false;
  bool _showingSkip = false;
  final MilestonePrompt _milestones = MilestonePrompt();

  void onChatChanged(
    BuildContext context, ChatService chat, {
    required ValueChanged<String> onGuestAvatarReady,
  }) {
    _milestones.onChatChanged(context, chat); // Boons & Bogies (§7)
    if (chat.chanceTimePendingTrigger) {
      chat.consumeChanceTimeTrigger();
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => showChanceTimeOverlay(context),
      );
    }
    if (chat.pendingGuestDetection != null && !_showingGuestDetection) {
      _showingGuestDetection = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _showGuestDetectionDialog(context, chat),
      );
    }
    if (chat.pendingPlaceMove != null && !_showingPlaceMove) {
      _showingPlaceMove = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _showPlaceMoveDialog(context, chat),
      );
    }
    if (chat.pendingPlaceMove == null &&
        chat.pendingPlaceMint != null && !_showingPlaceMint) {
      _showingPlaceMint = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _showPlaceMintDialog(context, chat),
      );
    }
    if (chat.pendingGuestPickerFilter != null && !_showingGuestPicker) {
      _showingGuestPicker = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _showGuestPickerDialog(context, chat),
      );
    }
    if (chat.pendingImagePromptReview != null && !_showingImageReview) {
      _showingImageReview = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _showImagePromptReviewDialog(context, chat),
      );
    }
    if (chat.pendingSkip != null && !_showingSkip) {
      _showingSkip = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _showSkipConfirm(context, chat),
      );
    }
    final evictPath = chat.guestAvatarEvictPath;
    if (evictPath != null) {
      chat.consumeGuestAvatarEvict();
      onGuestAvatarReady(evictPath);
    }
    final exitUndoName = chat.exitUndoOfferName;
    if (exitUndoName != null) {
      chat.consumeExitUndoOffer();
      final label = chat.exitUndoIsUserStep
          ? 'You stepped out to direct' : '$exitUndoName left the scene';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        final messenger = ScaffoldMessenger.of(context);
        messenger.clearSnackBars();
        messenger.showSnackBar(
          SnackBar(
            content: Text(label), duration: const Duration(seconds: 8), persist: false, action: SnackBarAction(
              label: 'UNDO', onPressed: () => chat.undoLastExit(),
            ),
          ),
        );
      });
    }
  }

  Future<void> _showSkipConfirm(BuildContext context, ChatService chat) async {
    final question = chat.pendingSkip;
    if (question == null || !context.mounted) {
      _showingSkip = false;
      return;
    }
    final answer = await showSkipConfirmDialog(
      context, question: question, changes: chat, isLive: () => identical(chat.pendingSkip, question),
    );
    _showingSkip = false;
    if (identical(chat.pendingSkip, question)) {
      chat.answerSkip(answer);
    } else if (chat.pendingSkip != null && context.mounted) {
      _showingSkip = true;
      await _showSkipConfirm(context, chat);
    }
  }

  Future<void> _showImagePromptReviewDialog(
    BuildContext context, ChatService chat,
  ) async {
    final prompt = chat.pendingImagePromptReview;
    if (prompt == null || !context.mounted) {
      _showingImageReview = false;
      return;
    }
    final result = await showDialog<String>(
      context: context, barrierDismissible: false, builder: (_) => ImagePromptReviewDialog(prompt: prompt),
    );
    _showingImageReview = false;
    chat.resolveImagePromptReview(result);
  }

  Future<void> _showPlaceMintDialog(
    BuildContext context, ChatService chat,
  ) async {
    try {
      await showPlaceMintFlow(context, chat);
    } finally {
      _showingPlaceMint = false;
    }
  }

  Future<void> _showPlaceMoveDialog(
    BuildContext context, ChatService chat,
  ) async {
    try {
      await showPlaceMoveFlow(context, chat);
    } finally {
      _showingPlaceMove = false;
    }
    if (chat.pendingPlaceMint != null && !_showingPlaceMint) {
      _showingPlaceMint = true;
      await _showPlaceMintDialog(context, chat);
    }
  }

  Future<void> _showGuestDetectionDialog(
    BuildContext context, ChatService chat,
  ) async {
    final detected = chat.pendingGuestDetection;
    if (detected == null || !context.mounted) {
      _showingGuestDetection = false;
      return;
    }
    final accepted = await showDialog<bool>(
      context: context, barrierDismissible: false, builder: (_) => SceneGuestDetectedDialog(
        detected: detected, hostName: chat.activeCharacter?.name ?? 'your character',
      ),
    );
    _showingGuestDetection = false;
    if (accepted == true) {
      await chat.acceptDetectedGuest();
    } else {
      chat.dismissDetectedGuest();
    }
  }

  Future<void> _showGuestPickerDialog(
    BuildContext context, ChatService chat,
  ) async {
    final initial = chat.pendingGuestPickerFilter;
    if (initial == null || !context.mounted) {
      _showingGuestPicker = false;
      chat.dismissGuestPicker();
      return;
    }
    final full = chat.pendingGuestPickerFull;
    final characters = chat.activeGroup != null
        ? chat.joinableGroupCharacters : chat.joinableGuestCharacters;
    final selected = await showDialog<CharacterCard>(
      context: context, builder: (_) => SceneGuestPickerDialog(
        characters: full
            ? characters : characters.where((card) => !card.isScenarioCard).toList(),
        initialFilter: initial, resolveImage: (card) => coverFor(chat, card),
      ),
    );
    _showingGuestPicker = false;
    chat.dismissGuestPicker();
    if (selected != null) {
      if (full) {
        await chat.joinFull(selected);
      } else {
        await chat.joinSceneGuest(selected);
      }
    }
  }
}

Future<void> showConvertToGroupPicker(
  BuildContext context, ChatService chat, {
  required File? Function(ChatService chat, CharacterCard card) coverFor,
}) async {
  final selected = await showDialog<CharacterCard>(
    context: context, builder: (_) => SceneGuestPickerDialog(
      characters: chat.joinableGuestCharacters, initialFilter: '', resolveImage: (card) => coverFor(chat, card),
    ),
  );
  if (selected != null) {
    await chat.joinFull(selected);
  }
}

Future<void> showChatImageStudio(
  BuildContext context, ChatService chatService, {
  required VoidCallback onAvatarsRefreshed,
}) async {

  final personaService = Provider.of<UserPersonaService>(
    context, listen: false,
  );
  final llmProvider = Provider.of<LLMProvider>(context, listen: false);
  final character = chatService.activeCharacter;

  final llmService = llmProvider.activeService.isReady
      ? llmProvider.activeService : null;

  String? worldInfo;
  try {
    final worldRepo = Provider.of<WorldRepository>(context, listen: false);
    final worlds = worldRepo.worlds;
    if (worlds.isNotEmpty) {
      worldInfo = worlds.first.description;
    }
  } catch (_) {}

  List<String>? recentMessages;
  String? lastMessage;
  final messages = chatService.messages;

  if (messages.isNotEmpty) {
    recentMessages = messages.reversed
        .take(12) .map((m) => m.displayText) .where((m) => m.isNotEmpty) .map(cleanVisualSourceText) .where((m) => m.isNotEmpty) .toList() .reversed .toList();

    final userName = personaService.persona.name;
    for (final m in messages.reversed) {
      final txt = cleanVisualSourceText(m.displayText);
      if (txt.isNotEmpty && m.sender != userName) {
        lastMessage = txt;
        break;
      }
    }
    lastMessage ??= cleanVisualSourceText(messages.last.displayText);
  }

  final currentExpression = chatService.currentExpressionLabel;
  final timeOfDay = chatService.timeService.timeOfDay;
  final bool isGroupNonObserver =
      chatService.isGroupMode && !chatService.observerMode;
  String? currentSpeakerId;
  if (isGroupNonObserver && messages.isNotEmpty) {
    final userName = personaService.persona.name; // already obtained above
    for (final m in messages.reversed) {
      final s = m.sender;
      if (s.isNotEmpty && s != userName) {
        currentSpeakerId = s;
        break;
      }
    }
  }

  if (!context.mounted) return;

  void Function(String path)? onAccept;

  final imageGenService = Provider.of<ImageGenService>(context, listen: false);
  final charRepo = Provider.of<CharacterRepository>(context, listen: false);
  Future<void> onSendToChat(Uint8List bytes, String prompt) async {
    final path = await imageGenService.saveImageToDisk(bytes);
    if (path != null) {
      await chatService.addGeneratedImageMessage(path, prompt);
    }
  }

  await showDialog(
    context: context, barrierDismissible: false, builder: (_) => ImageStudio(
      mode: ImageGenMode.customPrompt, customPrompt: null, lastMessage: lastMessage, characterName: character?.name, characterDescription: character?.description,
      characterPersonality: character?.personality, characterDbId: character?.dbId, characterImagePath: character?.imagePath, groupCharacters: chatService.isGroupMode
          ? [
              for (final c in chatService.groupCharacters)
                (
                  name: c.name, description: c.description, dbId: (chatService.originLibraryCardFor(c) ?? c).dbId,
                ),
            ]
          : const [],
      scenario: cleanVisualSourceText(character?.scenario ?? ''), worldInfo: cleanVisualSourceText(worldInfo ?? ''), personaName: personaService.persona.name,
      personaText: personaService.persona.persona, recentMessages: recentMessages, llmService: llmService, onAccept: onAccept, onSendToChat: onSendToChat, currentExpression: currentExpression,
      timeOfDay: timeOfDay, lightingHint: null, isGroupNonObserver: isGroupNonObserver, currentSpeakerId: currentSpeakerId, onExpressionsImported: (dbId) async {
        final fresh = await charRepo.getAvatarImages(dbId);
        final targets = [
          ...charRepo.characters, ?character, ...chatService.groupCharacters,
        ];
        for (final c in targets) {
          if (c.dbId == dbId ||
              chatService.originLibraryCardFor(c)?.dbId == dbId) {
            c.avatarImages = List<AvatarImage>.from(fresh);
          }
        }
        onAvatarsRefreshed();
      },
    ),
  );
}
