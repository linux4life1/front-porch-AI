// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/utils/character_id.dart';
import 'package:front_porch_ai/services/chat/doors/media/image_prompt_crafter.dart';
import 'package:front_porch_ai/services/chat/doors/media/photo_turns.dart';
import 'package:front_porch_ai/services/chat/image_command_service.dart';
import 'package:front_porch_ai/services/chat/lookup_force.dart';
import 'package:front_porch_ai/services/chat/mediawiki_search.dart';
import 'package:front_porch_ai/services/chat/doors/turn/scenario_prompt.dart';
import 'package:front_porch_ai/services/chat/session_state.dart';
import 'package:front_porch_ai/services/chat/web_search_service.dart';
import 'package:front_porch_ai/services/chat/wiki_search_service.dart';
import 'package:front_porch_ai/services/image/image.dart' show ImageSource, ImageSourceKind, withImageSource;
import 'package:front_porch_ai/services/image_gen_service.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';
import 'package:front_porch_ai/services/world_repository.dart';

typedef ChatStatusLine = void Function(String? msg, {bool isError, bool sticky});

class MediaDoor extends ChangeNotifier {
  MediaDoor({
    required ChatSessionState session,
    required StorageService storage,
    required UserPersonaService personas,
    required WorldRepository worlds,
    required ImageGenService? Function() imageGen,
    required LLMProvider? Function() llmProvider,
    required LLMService? Function() craftLlm,
    required Future<void> Function() saveChat,
    required bool Function() isBusy,
    required ChatStatusLine setStatus,
    required bool Function(String? token) sceneChanged,
    required List<CharacterCard> Function() guestCards,
    required String Function(CharacterCard card) characterIdFor,
    required String? Function() expressionLabel,
    required String Function() timeOfDay,
  }) : _session = session,
       _storage = storage,
       _imageGen = imageGen,
       _saveChat = saveChat,
       _isBusy = isBusy,
       _setStatus = setStatus,
       _sceneChanged = sceneChanged,
       _characterIdFor = characterIdFor,
       _photos = PhotoTurns(session: session, storage: storage, imageGen: imageGen, llmProvider: llmProvider, saveChat: saveChat, sceneChanged: sceneChanged),
       _crafter = ImagePromptCrafter(
         session: session,
         storage: storage,
         personas: personas,
         worlds: worlds,
         llm: craftLlm,
         guestCards: guestCards,
         expressionLabel: expressionLabel,
         timeOfDay: timeOfDay,
       );

  final ChatSessionState _session;
  final StorageService _storage;
  final ImageGenService? Function() _imageGen;
  final Future<void> Function() _saveChat;
  final bool Function() _isBusy;
  final ChatStatusLine _setStatus;
  final bool Function(String? token) _sceneChanged;
  final String Function(CharacterCard card) _characterIdFor;
  final PhotoTurns _photos;
  final ImagePromptCrafter _crafter;

  ImageCommandService? _imageCommand;

  String? _pendingImagePromptReview;
  Completer<String?>? _imageReviewCompleter;

  String? _pendingForcedWebQuery;
  String? _pendingForcedWikiQuery;

  late final WebSearchService webSearchService = WebSearchService(
    getApiKey: () => _storage.webSearchSettings.searchApiKey,
    getGlobalDefault: () => _storage.webSearchSettings.webSearchDefault,
  );

  late final WikiSearchService wikiSearchService = WikiSearchService(getBaseUrl: () => _storage.webSearchSettings.wikiUrlForChat(_session.currentSessionId));

  String? get pendingImagePromptReview => _pendingImagePromptReview;

  bool get isGeneratingChatImage => _imageCommand?.generating ?? false;

  void resolveImagePromptReview(String? prompt) {
    final completer = _imageReviewCompleter;
    if (completer == null) return;
    _pendingImagePromptReview = null;
    _imageReviewCompleter = null;
    completer.complete(prompt);
    notifyListeners();
  }

  Future<void> runImageCommand(String args) => withImageSource(
    ImageSource(ImageSourceKind.chat, _session.activeGroup?.name ?? _session.activeCharacter?.name ?? ''),
    () => ensureImageCommand().handle(args),
  );

  ImageCommandService ensureImageCommand() {
    return _imageCommand ??= ImageCommandService(
      isConfigured: () => _imageGen()?.isConfigured ?? false,
      isBusy: _isBusy,
      onStatus: (message, {bool sticky = false}) => _setStatus(message, isError: message.startsWith('⚠'), sticky: sticky),
      craftPrompt: (request) async {
        final crafted = await _craftImageCommandPrompt(request);
        if (crafted == null || crafted.trim().isEmpty) return '';
        if (!_storage.imageGenSettings.imageGenPromptReview) {
          return crafted;
        }
        _pendingImagePromptReview = crafted;
        _imageReviewCompleter = Completer<String?>();
        notifyListeners();
        final reviewed = await _imageReviewCompleter!.future;
        if (reviewed == null || reviewed.trim().isEmpty) {
          _setStatus('Image generation cancelled.');
          return null;
        }
        return reviewed.trim();
      },
      generate: (prompt, request) => _imageGen()!.generateImage(
        prompt: prompt,
        negativePrompt: _storage.imageGenSettings.imageGenNegativePrompt.trim(),
        isPortrait: request.kind == ImageCommandKind.me || request.kind == ImageCommandKind.character,
      ),
      saveImage: (bytes) => _imageGen()!.saveImageToDisk(bytes),
      snapshotSession: () => _session.currentSessionId,
      attachToChat: (path, prompt, request, launchToken) async {
        if (_sceneChanged(launchToken as String?)) {
          _setStatus(
            '🎨 Image is ready, but you left the chat it was made for — '
            'open that chat and use /image again to add it.',
            isError: true,
          );
          return false;
        }
        final speaker = _crafter.speakerFor(request);
        await addGeneratedImageMessage(
          path,
          prompt,
          senderName: speaker?.name,
          characterId: _session.activeGroup != null && speaker != null ? _characterIdFor(speaker) : null,
        );
        return true;
      },
      notifyRunStateChanged: notifyListeners,
    );
  }

  Future<String?> _craftImageCommandPrompt(ImageCommandRequest request, {String? instruction}) async {
    final igs = _imageGen();
    if (igs == null) return null;
    return _crafter.craft(igs, request, instruction: instruction);
  }

  Future<String?> craftStudioPrompt(String subject, String instruction) {
    final typed = instruction.trim();
    final request = ImageCommandRequest(switch (subject) {
      'char' => ImageCommandKind.character,
      'persona' => ImageCommandKind.me,
      _ => ImageCommandKind.scene,
    });
    return _craftImageCommandPrompt(request, instruction: typed.isEmpty ? null : typed);
  }

  Future<void> addGeneratedImageMessage(String path, String prompt, {String? senderName, String? characterId}) async {
    if (_session.activeCharacter == null && _session.activeGroup == null) {
      return;
    }
    _session.messages.add(
      ChatMessage(
        text: '',
        sender: senderName ?? _session.activeCharacter?.name ?? 'Narrator',
        isUser: false,
        characterId: characterId,
        metadata: {'is_generated_image': true, 'image_path': path, 'image_prompt': prompt},
      ),
    );
    await _saveChat();
    notifyListeners();
  }

  bool get photoTurnInFlight => _photos.inFlight;

  Future<String?> persistTurnImage(Uint8List? bytes) => _photos.persistTurnImage(bytes);

  Future<bool> runBlindPhotoCaption(ChatMessage userMsg, String imagePath, String? token) => _photos.runBlindPhotoCaption(userMsg, imagePath, token);

  Future<void> runVisionPhotoCaption(ChatMessage userMsg, String imagePath, String? token) => _photos.runVisionPhotoCaption(userMsg, imagePath, token);

  Future<List<String>?> buildTurnImages(GenerationMode mode) => _photos.buildTurnImages(mode);

  String get wikiBaseUrl => _storage.webSearchSettings.wikiUrlForChat(_session.currentSessionId);

  bool get webSearchDefault => _storage.webSearchSettings.webSearchDefault;

  bool get wikiLookupAvailable => parseWikiBaseUrl(wikiBaseUrl) != null;

  bool get lookupsActive => webSearchService.isActive || wikiSearchService.isActive;

  void beginUserSend() {
    webSearchService.beginUserSend();
    wikiSearchService.beginUserSend();
  }

  void resetForFreshChat() {
    webSearchService.resetForFreshChat();
    wikiSearchService.resetForFreshChat();
  }

  void armForcedLookup({String? webQuery, String? wikiQuery}) {
    final web = webQuery?.trim() ?? '';
    final wiki = wikiQuery?.trim() ?? '';
    _pendingForcedWebQuery = web.isEmpty ? null : web;
    _pendingForcedWikiQuery = wiki.isEmpty ? null : wiki;
  }

  (String?, String?) takeForcedLookup() {
    final armed = (_pendingForcedWebQuery, _pendingForcedWikiQuery);
    _pendingForcedWebQuery = null;
    _pendingForcedWikiQuery = null;
    return armed;
  }

  String? lookupCommandBlock(String raw, {bool scenario = false}) {
    final parsed = parseLookupForce(raw);
    if (!parsed.attempted) return null;
    if (parsed.error != null) return parsed.error;
    if (scenario) return scenarioLookupUnavailable;
    return lookupForceUnavailable(webQuery: parsed.webQuery, wikiQuery: parsed.wikiQuery, webEnabled: webSearchDefault, hasWiki: wikiLookupAvailable);
  }

  void announceLookupForce(String message) {
    _setStatus(message, isError: true);
  }

  Future<ForcedLookupOutcome?> runForcedLookup({
    String? webQuery,
    String? wikiQuery,
    bool bot = false,
  }) async {
    if ((webQuery == null || webQuery.isEmpty) && (wikiQuery == null || wikiQuery.isEmpty)) {
      return null;
    }
    beginUserSend();
    return runForcedLookups(
      web: webSearchService,
      wiki: wikiSearchService,
      webQuery: webQuery,
      wikiQuery: wikiQuery,
      bot: bot,
    );
  }

  Future<void> setWikiBaseUrl(String url) async {
    final settings = _storage.webSearchSettings;
    await settings.applyWikiUrlForSession(_session.currentSessionId, url);
    final canonical = url.trim().isEmpty ? '' : (parseWikiBaseUrl(url)?.origin ?? '');
    final card = _session.activeCharacter;
    if (_session.activeGroup == null && card != null && canonical.isNotEmpty) {
      await settings.setWikiUrlForCharacter(card.stableGroupId, canonical);
    }
    notifyListeners();
  }

  Future<void> seedWikiForNewSession() async {
    final sid = _session.currentSessionId;
    if (sid == null || sid.isEmpty) return;
    final url = _storage.webSearchSettings.wikiUrlToSeedForNewChat(isGroup: _session.activeGroup != null, characterId: _session.activeCharacter?.stableGroupId);
    if (url == null) return;
    await _storage.webSearchSettings.setChatWikiUrl(sid, url);
  }

  Future<void> copyWikiForForkedSession(String oldSessionId) async {
    final sid = _session.currentSessionId;
    if (sid == null || sid.isEmpty) return;
    final settings = _storage.webSearchSettings;
    if (!settings.hasSessionWikiOverride(oldSessionId)) return;
    await settings.setChatWikiUrl(sid, settings.wikiUrlForChat(oldSessionId));
  }
}
