// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/caption/local_caption_service.dart';
import 'package:front_porch_ai/services/capability/vision_support_resolver.dart';
import 'package:front_porch_ai/services/chat/session_state.dart';
import 'package:front_porch_ai/services/image_gen_service.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/vision_eval.dart';

class PhotoTurns {
  PhotoTurns({
    required ChatSessionState session,
    required StorageService storage,
    required ImageGenService? Function() imageGen,
    required LLMProvider? Function() llmProvider,
    required Future<void> Function() saveChat,
    required bool Function(String? token) sceneChanged,
  }) : _session = session,
       _storage = storage,
       _imageGen = imageGen,
       _llmProvider = llmProvider,
       _saveChat = saveChat,
       _sceneChanged = sceneChanged;

  final ChatSessionState _session;
  final StorageService _storage;
  final ImageGenService? Function() _imageGen;
  final LLMProvider? Function() _llmProvider;
  final Future<void> Function() _saveChat;
  final bool Function(String? token) _sceneChanged;

  bool get inFlight => _inFlight;
  bool _inFlight = false;

  Future<String?> persistTurnImage(Uint8List? bytes) async {
    if (bytes == null) return null;
    final igs = _imageGen();
    if (igs == null) return null;
    return igs.saveImageToDisk(bytes);
  }

  Future<bool> runBlindPhotoCaption(ChatMessage userMsg, String imagePath, String? token) async {
    final provider = _llmProvider();
    if (provider == null) return true;
    _inFlight = true;
    try {
      final support = await VisionSupportResolver.instance.resolveForActiveLlm(
        backend: provider.activeBackend,
        storage: _storage,
      );
      if (_sceneChanged(token)) return false;
      if (support.supported) return true;
      LocalCaptionService.instance.configure(_storage.rootPath);
      final caption = await LocalCaptionService.instance.captionImage(imagePath);
      if (_sceneChanged(token)) return false;
      if (caption != null && caption.isNotEmpty) {
        await _stampImageCaption(userMsg, caption);
      }
      return true;
    } finally {
      _inFlight = false;
    }
  }

  Future<void> runVisionPhotoCaption(ChatMessage userMsg, String imagePath, String? token) async {
    if (_llmProvider() == null || _sceneChanged(token)) return;
    _inFlight = true;
    try {
      final support = await VisionSupportResolver.instance.resolveForActiveLlm(
        backend: _llmProvider()!.activeBackend,
        storage: _storage,
      );
      if (!support.supported || _sceneChanged(token)) return;
      final caption = await captionChatImage(llm: _llmProvider()!.activeService, imagePath: imagePath);
      if (caption != null && caption.isNotEmpty && !_sceneChanged(token)) {
        await _stampImageCaption(userMsg, caption);
      }
    } finally {
      _inFlight = false;
    }
  }

  Future<void> _stampImageCaption(ChatMessage userMsg, String caption) async {
    userMsg.activeMetadata = {...?userMsg.activeMetadata, 'image_caption': caption};
    await _saveChat();
  }

  Future<List<String>?> buildTurnImages(GenerationMode mode) async {
    final messages = _session.messages;
    if (_llmProvider() == null || messages.isEmpty) return null;
    var lastUserIdx = -1;
    for (var i = messages.length - 1; i >= 0; i--) {
      if (messages[i].isUser) {
        lastUserIdx = i;
        break;
      }
    }
    if (lastUserIdx < 0) return null;
    final md = messages[lastUserIdx].activeMetadata;
    final path = md?['is_user_image'] == true ? md!['image_path'] as String? : null;
    if (path == null) return null;

    final last = messages.length - 1;
    final isFreshOrRegen = lastUserIdx == last;
    final isContinueOfReply = mode == GenerationMode.continue_ && lastUserIdx == last - 1 && !messages.last.isUser;
    if (!isFreshOrRegen && !isContinueOfReply) return null;

    final support = await VisionSupportResolver.instance.resolveForActiveLlm(
      backend: _llmProvider()!.activeBackend,
      storage: _storage,
    );
    if (!support.supported) return null;
    try {
      return [base64Encode(await File(path).readAsBytes())];
    } catch (e) {
      debugPrint('[Vision] cannot read attached photo: $e');
      return null;
    }
  }
}
