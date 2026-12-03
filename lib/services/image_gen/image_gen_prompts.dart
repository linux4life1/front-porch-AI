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

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/image/image.dart';
import 'package:front_porch_ai/services/image_prompt/image_prompt.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';

const Map<String, String> imageStyleLabels = {
  'photorealistic': 'Photorealistic',
  'anime': 'Anime / Manga',
  'fantasy_art': 'Fantasy Art',
  'oil_painting': 'Oil Painting',
  'digital_art': 'Digital Art',
  'watercolor': 'Watercolor',
};

class ImageGenPrompts {
  ImageGenPrompts(this._storage);

  final StorageService _storage;

  late final ImagePromptBuilder _promptBuilder = ImagePromptBuilder();

  Future<String> generateSmartPrompt({
    required ImageGenMode mode,
    required String style,
    LLMService? llmService,
    String? customPrompt,
    String? lastMessage,
    String? characterName,
    String? characterDescription,
    String? characterPersonality, // kept for signature compatibility during transition (ignored for visuals)
    String? scenario,
    String? worldInfo,
    String? personaName,
    String? personaText,
    List<String>? recentMessages,
    String? currentExpression,
    String? timeOfDay,
    String? lightingHint,
    bool isGroupNonObserver = false,
    String? currentSpeakerId,
    String? userInstruction,
  }) async {
    final paradigm = _storage.imageGenSettings.imageGenPromptParadigm;

    final ctx = _buildPromptContext(
      mode: mode,
      style: style,
      paradigm: paradigm,
      customPrompt: customPrompt,
      lastMessage: lastMessage,
      characterName: characterName,
      characterDescription: characterDescription,
      scenario: scenario,
      worldInfo: worldInfo,
      personaName: personaName,
      personaText: personaText,
      recentMessages: recentMessages,
      currentExpression: currentExpression,
      timeOfDay: timeOfDay,
      lightingHint: lightingHint,
      isGroupNonObserver: isGroupNonObserver,
      currentSpeakerId: currentSpeakerId,
      userInstruction: userInstruction,
    );

    final effectiveBuilder = (llmService != null && llmService.isReady)
        ? ImagePromptBuilder(llmService: llmService)
        : _promptBuilder;

    try {
      return await effectiveBuilder.buildPrompt(ctx);
    } catch (e) {
      debugPrint('ImageGen: Builder failed ($e), using ultimate fallback');
      final fbCtx = _buildPromptContext(
        mode: mode,
        style: style,
        paradigm: paradigm,
        customPrompt: customPrompt,
        lastMessage: lastMessage,
        characterName: characterName,
        characterDescription: characterDescription,
        scenario: scenario,
        worldInfo: worldInfo,
        personaName: personaName,
        personaText: personaText,
        recentMessages: recentMessages,
        currentExpression: currentExpression,
        timeOfDay: timeOfDay,
        lightingHint: lightingHint,
        isGroupNonObserver: isGroupNonObserver,
        currentSpeakerId: currentSpeakerId,
        userInstruction: userInstruction,
      );
      return effectiveBuilder.buildStaticPrompt(fbCtx);
    }
  }

  String buildPrompt({
    required ImageGenMode mode,
    String? customPrompt,
    String? lastMessage,
    String? characterName,
    String? characterDescription,
    String? characterPersonality, // signature compat only (personality is never visual)
    String? scenario,
    String? worldInfo,
    String? personaName,
    String? personaText,
    List<String>? recentMessages,
    String? currentExpression,
    String? timeOfDay,
    String? lightingHint,
    bool isGroupNonObserver = false,
    String? currentSpeakerId,
    String? userInstruction,
  }) {
    final paradigm = _storage.imageGenSettings.imageGenPromptParadigm;
    final style = _storage.imageGenSettings.imageGenStyle;

    final ctx = _buildPromptContext(
      mode: mode,
      style: style,
      paradigm: paradigm,
      customPrompt: customPrompt,
      lastMessage: lastMessage,
      characterName: characterName,
      characterDescription: characterDescription,
      scenario: scenario,
      worldInfo: worldInfo,
      personaName: personaName,
      personaText: personaText,
      recentMessages: recentMessages,
      currentExpression: currentExpression,
      timeOfDay: timeOfDay,
      lightingHint: lightingHint,
      isGroupNonObserver: isGroupNonObserver,
      currentSpeakerId: currentSpeakerId,
      userInstruction: userInstruction,
    );

    try {
      return _promptBuilder.buildStaticPrompt(ctx);
    } catch (_) {
      return (customPrompt ?? lastMessage ?? 'a scene');
    }
  }
}

ImageGenContext _buildPromptContext({
  required ImageGenMode mode,
  required String style,
  required String paradigm,
  String? customPrompt,
  String? lastMessage,
  String? characterName,
  String? characterDescription,
  String? scenario,
  String? worldInfo,
  String? personaName,
  String? personaText,
  List<String>? recentMessages,
  String? currentExpression,
  String? timeOfDay,
  String? lightingHint,
  bool isGroupNonObserver = false,
  String? currentSpeakerId,
  String? userInstruction,
}) {
  return ImageGenContext(
    mode: mode,
    style: style,
    paradigm: paradigm,
    characterName: characterName,
    characterDescription: characterDescription,
    lastMessage: (mode == ImageGenMode.customPrompt ? customPrompt : lastMessage),
    scenario: scenario,
    worldInfo: worldInfo,
    personaName: personaName,
    personaText: personaText,
    recentMessages: recentMessages,
    currentExpression: currentExpression,
    timeOfDay: timeOfDay,
    lightingHint: lightingHint,
    isGroupNonObserver: isGroupNonObserver,
    currentSpeakerId: currentSpeakerId,
    userInstruction: userInstruction,
  );
}
