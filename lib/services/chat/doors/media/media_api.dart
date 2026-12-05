// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.


import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat_service.dart';

extension ChatServiceImages on ChatService {
  String? get pendingImagePromptReview => mediaDoor.pendingImagePromptReview;
  bool get isGeneratingChatImage => mediaDoor.isGeneratingChatImage;
  void resolveImagePromptReview(String? prompt) =>
      mediaDoor.resolveImagePromptReview(prompt);
  Future<String?> craftStudioPrompt(String subject, String instruction) =>
      mediaDoor.craftStudioPrompt(subject, instruction);
}

extension ChatServicePhoto on ChatService {
  Future<bool> runBlindPhotoCaption(
    ChatMessage userMsg, String imagePath, String? token,
  ) => mediaDoor.runBlindPhotoCaption(userMsg, imagePath, token);
  Future<void> runVisionPhotoCaption(
    ChatMessage userMsg, String imagePath, String? token,
  ) => mediaDoor.runVisionPhotoCaption(userMsg, imagePath, token);
  Future<List<String>?> buildTurnImages(GenerationMode mode) =>
      mediaDoor.buildTurnImages(mode);

  bool get isPhotoTurnInFlight => mediaDoor.photoTurnInFlight;
}

extension ChatServiceWebSearch on ChatService {
  bool get webSearchEnabled => mediaDoor.webSearchDefault;
  bool get wikiLookupAvailable => mediaDoor.wikiLookupAvailable;
  String? lookupCommandBlock(String raw) => mediaDoor.lookupCommandBlock(
    raw, scenario: activeGroup == null && sessionGenSettings.soloScenario != null,
  );
  void announceLookupForce(String message) =>
      mediaDoor.announceLookupForce(message);
}
