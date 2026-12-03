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
import 'package:front_porch_ai/services/storage/settings/remote_api_key_vault.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/comfy_ui_service.dart';
import 'package:front_porch_ai/services/image/image.dart';
import 'package:front_porch_ai/services/capability/capability.dart';
import 'package:front_porch_ai/services/image_gen/image_gen.dart';

export 'image/image_gen_types.dart';
export 'image_gen/image_gen_local_admin.dart' show refreshA1111LorasAt;

class ImageGenService extends ChangeNotifier {
  final StorageService _storage;
  ImageBatchService? _batches;
  ImageBatchService get batches => _batches ??= ImageBatchService(_storage, this);
  @override
  void dispose() {
    _batches?.dispose();
    super.dispose();
  }

  late final ImageGenStatus _status = ImageGenStatus(notifyListeners);
  late final ImageGenClients _clients = ImageGenClients(_storage);
  late final ImageGenLocalAdmin _admin = ImageGenLocalAdmin(_storage, _clients, unloadViaService: unloadLocalModel);
  late final ImageGenJob _job = ImageGenJob(_storage, _status, _clients, _admin, switchLocalModel: switchLocalModel);
  late final ImageGenPrompts _prompts = ImageGenPrompts(_storage);
  late final ImageGenDisk _disk = ImageGenDisk(_storage, _clients, _status);
  late final ImageGenPackLock _pack = ImageGenPackLock(_status, _clients);

  double? get genProgress => _status.genProgress;
  Uint8List? get genPreview => _status.genPreview;

  bool get isGenerating => _status.isGenerating;
  String get statusMessage => _status.statusMessage;
  Uint8List? get lastGeneratedImage => _status.lastGeneratedImage;
  String? get lastSavedPath => _status.lastSavedPath;

  bool get isConfigured => _clients.isConfigured;

  ImageGenService(this._storage);

  Future<void> nudgeComfyFree() => _clients.nudgeComfyFree();

  Future<Uint8List?> generateImage({
    required String prompt,
    String? negativePrompt,
    String? size,
    Uint8List? referenceImage,
    String? model,
    bool isPortrait = false,
    int? seed,
    double? denoise,
    StudioIntent intent = StudioIntent.create,
    double? editStrength,
  }) => _job.run(
    prompt: prompt,
    negativePrompt: negativePrompt,
    size: size,
    referenceImage: referenceImage,
    model: model,
    isPortrait: isPortrait,
    seed: seed,
    denoise: denoise,
    intent: intent,
    editStrength: editStrength,
  );

  List<ImageModelInfo> get cachedImageModels => _clients.remoteModels;

  Future<List<ImageModelInfo>> fetchImageModels() async {
    final account = _clients.remoteAccount;
    final apiUrl = account.url;
    final apiKey = account.key;
    if (apiUrl.isEmpty || apiKey.isEmpty) return const [];

    final models = remoteApiUrlIsXai(apiUrl)
        ? await fetchXaiImageModels(apiUrl, apiKey)
        : isOpenRouterStyle(apiUrl)
        ? await fetchOpenRouterImageModels(apiUrl, apiKey)
        : await fetchNanoImageModels(apiUrl, apiKey);
    _clients.remoteModels = models;
    return models;
  }

  static const Map<String, String> styleLabels = imageStyleLabels;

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
  }) => _prompts.generateSmartPrompt(
    mode: mode,
    style: style,
    llmService: llmService,
    customPrompt: customPrompt,
    lastMessage: lastMessage,
    characterName: characterName,
    characterDescription: characterDescription,
    characterPersonality: characterPersonality,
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

  Future<bool> testLocalConnection(String baseUrl) => _admin.testLocalConnection(baseUrl);

  Future<List<String>> fetchA1111Models(String baseUrl) => _admin.fetchA1111Models(baseUrl);

  Future<List<String>> fetchDrawThingsModels(String baseUrl) => _admin.fetchDrawThingsModels();

  Future<Map<String, String>> fetchDrawThingsModelVersions(String baseUrl) => _admin.fetchDrawThingsModelVersions();

  Future<List<LoraOption>> fetchDrawThingsLoras(String baseUrl) => _admin.fetchDrawThingsLoras();

  Future<List<String>> fetchComfyModels(String baseUrl) => _clients.comfyUi.fetchModels();

  Future<ComfyFileCatalog> fetchComfyCatalog(String baseUrl) => _clients.comfyUi.fetchCatalog();

  Future<List<LoraOption>> fetchComfyLoras(String baseUrl) => _admin.fetchComfyLoras();

  Future<List<String>> fetchComfySamplers(String baseUrl) => _clients.comfyUi.fetchSamplers();

  Future<List<LoraOption>> fetchA1111Loras(String baseUrl) => _admin.fetchA1111Loras(baseUrl);

  Future<bool> unloadLocalModel(String baseUrl) => _admin.unloadLocalModel(baseUrl);

  Future<bool> switchLocalModel(String baseUrl, String modelName) => _admin.switchLocalModel(baseUrl, modelName);

  Future<List<String>> fetchA1111Samplers(String baseUrl) => _admin.fetchA1111Samplers(baseUrl);

  Future<List<String>> fetchA1111Schedulers(String baseUrl) => _admin.fetchA1111Schedulers(baseUrl);

  static Map<String, dynamic> buildA1111Payload({
    required String prompt,
    required String negativePrompt,
    required int width,
    required int height,
    required int steps,
    required double cfgScale,
    required String samplerName,
    required String scheduler,
    required int seed,
    String? referenceImageB64,
    double denoise = 0.5,
  }) => buildA1111PayloadMap(
    prompt: prompt,
    negativePrompt: negativePrompt,
    width: width,
    height: height,
    steps: steps,
    cfgScale: cfgScale,
    samplerName: samplerName,
    scheduler: scheduler,
    seed: seed,
    referenceImageB64: referenceImageB64,
    denoise: denoise,
  );

  Future<String?> saveImageToDisk([Uint8List? imageBytes, String? preferredFileName]) =>
      _disk.saveImageToDisk(imageBytes, preferredFileName);

  Future<String?> saveAvatarToDisk(Uint8List? imageBytes, {String? characterName}) =>
      _disk.saveAvatarToDisk(imageBytes, characterName: characterName);

  String buildPrompt({
    required ImageGenMode mode,
    String? customPrompt,
    String? lastMessage,
    String? characterName,
    String? characterDescription,
    String? characterPersonality,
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
  }) => _prompts.buildPrompt(
    mode: mode,
    customPrompt: customPrompt,
    lastMessage: lastMessage,
    characterName: characterName,
    characterDescription: characterDescription,
    characterPersonality: characterPersonality,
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

  Future<bool> refreshA1111Loras(String baseUrl) => refreshA1111LorasAt(baseUrl);

  Future<List<String>?> startExpressionPack(
    List<String> emotions,
    Future<List<String>> Function(List<String> emotions) driver,
  ) => startExpressionPackOn(this, emotions, driver);

  Future<Uint8List?> expressionFrame({
    required String prompt,
    String? negativePrompt,
    String? size,
    Uint8List? referenceImage,
    int? seed,
    double? denoise,
    StudioIntent intent = StudioIntent.create,
    double? editStrength,
  }) => expressionFrameOn(
    this,
    prompt: prompt,
    negativePrompt: negativePrompt,
    size: size,
    referenceImage: referenceImage,
    seed: seed,
    denoise: denoise,
    intent: intent,
    editStrength: editStrength,
  );

  bool get comfyCancelIsPending => _pack.comfyCancelIsPending;

  Future<void> cancelJob() => cancelJobOn(this);

  static ImageGenPackLock? _packLockOf(ImageGenService gen) {
    try {
      return gen._pack;
    } on NoSuchMethodError {
      return null;
    }
  }

  static Future<List<String>?> startExpressionPackOn(
    ImageGenService gen,
    List<String> emotions,
    Future<List<String>> Function(List<String> emotions) driver,
  ) async {
    final lock = _packLockOf(gen);
    if (lock == null) return driver(List<String>.from(emotions));
    return lock.start(emotions, driver);
  }

  static Future<Uint8List?> expressionFrameOn(
    ImageGenService gen, {
    required String prompt,
    String? negativePrompt,
    String? size,
    Uint8List? referenceImage,
    int? seed,
    double? denoise,
    StudioIntent intent = StudioIntent.create,
    double? editStrength,
  }) {
    final lock = _packLockOf(gen);
    if (lock != null && lock.inFlight) {
      return gen._job.run(
        prompt: prompt,
        negativePrompt: negativePrompt,
        size: size,
        referenceImage: referenceImage,
        seed: seed,
        denoise: denoise,
        intent: intent,
        editStrength: editStrength,
        fromPack: true,
      );
    }
    return gen.generateImage(
      prompt: prompt,
      negativePrompt: negativePrompt,
      size: size,
      referenceImage: referenceImage,
      seed: seed,
      denoise: denoise,
      intent: intent,
      editStrength: editStrength,
    );
  }

  static Future<void> cancelJobOn(ImageGenService gen) async {
    final lock = _packLockOf(gen);
    if (lock == null) return;
    await lock.cancel();
  }
}
