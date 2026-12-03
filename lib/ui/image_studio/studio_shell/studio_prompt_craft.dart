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
import 'package:front_porch_ai/ui/theme/app_colors.dart';

import '../image_studio.dart';

LLMService? liveStudioLlm(BuildContext context, LLMService? launchLlm, {bool toast = false}) {
  final live = Provider.of<LLMProvider?>(context, listen: false)?.activeService;
  if (live?.isReady == true) return live;
  if (launchLlm != null && launchLlm.isReady) return launchLlm;
  if (toast) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'LLM not ready for smart crafting (using static quality)',
          style: TextStyle(color: AppColors.textPrimary(context)),
        ),
        backgroundColor: AppColors.surfaceContainerOf(context),
      ),
    );
  }
  return null;
}

Future<String> craftStudioImagePrompt(
  ImageStudio launch, {
  required ImageGenService service,
  required LLMService? llm,
  required ImageGenMode mode,
  required String style,
  String? characterName,
  String? characterDescription,
  String? currentExpression,
  String? userInstruction,
}) {
  return service.generateSmartPrompt(
    mode: mode,
    style: style,
    llmService: llm,
    customPrompt: launch.customPrompt,
    lastMessage: launch.lastMessage,
    characterName: characterName,
    characterDescription: characterDescription,
    characterPersonality: launch.characterPersonality,
    scenario: launch.scenario,
    worldInfo: launch.worldInfo,
    personaName: launch.personaName,
    personaText: launch.personaText,
    recentMessages: launch.recentMessages,
    currentExpression: currentExpression ?? launch.currentExpression,
    timeOfDay: launch.timeOfDay,
    lightingHint: launch.lightingHint,
    isGroupNonObserver: launch.isGroupNonObserver,
    currentSpeakerId: launch.currentSpeakerId,
    userInstruction: userInstruction,
  );
}

Future<void> craftIntoPromptBox(
  BuildContext context,
  ImageStudio launch, {
  required ImageGenMode mode,
  required String style,
  required String box,
  required VoidCallback onStart,
  required ValueChanged<String> onCrafted,
  required ValueChanged<String> onFailed,
}) async {
  final liveLlm = liveStudioLlm(context, launch.llmService, toast: true);
  if (liveLlm == null) return;
  onStart();
  try {
    final crafted = await craftStudioImagePrompt(
      launch,
      service: Provider.of<ImageGenService>(context, listen: false),
      llm: liveLlm,
      mode: mode,
      style: style,
      characterName: launch.characterName,
      characterDescription: launch.characterDescription,
      userInstruction: box.trim().isNotEmpty ? box.trim() : null,
    );
    if (context.mounted) onCrafted(crafted);
  } catch (e) {
    if (context.mounted) {
      onFailed('Craft failed: ${e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '')}');
    }
  }
}

Future<String> craftPackBasePrompt(
  BuildContext context,
  ImageStudio launch,
  CharacterCard card,
  String? instruction, {
  required String style,
}) => craftStudioImagePrompt(
  launch,
  service: context.read<ImageGenService>(),
  llm: liveStudioLlm(context, launch.llmService),
  mode: ImageGenMode.characterPortrait,
  style: style,
  characterName: card.name,
  characterDescription: card.description,
  currentExpression: 'neutral',
  userInstruction: instruction,
);
