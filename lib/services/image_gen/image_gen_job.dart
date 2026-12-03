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

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/capability/capability.dart';
import 'package:front_porch_ai/services/image/image.dart';
import 'package:front_porch_ai/services/image_gen/image_gen.dart';
import 'package:front_porch_ai/services/storage/settings/remote_api_key_vault.dart';
import 'package:front_porch_ai/services/storage_service.dart';

class ImageGenJob {
  ImageGenJob(
    this._storage,
    this._status,
    this._clients,
    this._admin, {
    required Future<bool> Function(String baseUrl, String modelName) switchLocalModel,
  }) : _switchLocalModel = switchLocalModel;

  final StorageService _storage;
  final ImageGenStatus _status;
  final ImageGenClients _clients;
  final ImageGenLocalAdmin _admin;
  final Future<bool> Function(String baseUrl, String modelName) _switchLocalModel;

  Future<Uint8List?> run({
    required String prompt,
    String? negativePrompt,
    String? size,
    Uint8List? referenceImage, // img2img reference: honored by all three local backends
    String? model,
    bool isPortrait = false,
    int? seed,
    double? denoise,
    StudioIntent intent = StudioIntent.create,
    double? editStrength,
    bool fromPack = false,
  }) async {
    final nested = fromPack && _status.packFlight;
    if (fromPack && !_status.packFlight) return null;
    if (!nested && _status.isGenerating) {
      _status.statusMessage = kAlreadyGeneratingMessage;
      _status.notify();
      debugPrint('[ImageGen] generateImage refused — a generation is running.');
      return null;
    }
    if (!nested) {
      _clients.comfyOrNull?.clearCancel();
      _status.isGenerating = true;
      _status.statusMessage = 'Generating image...';
      _status.lastGeneratedImage = null;
      _status.lastSavedPath = null;
      _status.genProgress = null;
      _status.genPreview = null;
      _status.notify();
    }

    negativePrompt ??= _storage.imageGenSettings.imageGenNegativePrompt;

    if (size == null && isPortrait) {
      final (w, h) = parseImageGenSize(_storage.imageGenSettings.imageGenSize);
      if (w > h) size = '${h}x$w';
    }

    try {
      Uint8List imageBytes;

      final backend = ImageGenBackend.fromKey(_storage.imageGenSettings.imageGenBackend);
      final remoteAccount = backend == ImageGenBackend.remote ? _clients.remoteAccount : null;
      final plan = planImageJob(
        backend: backend,
        intent: intent,
        explicitModel: model,
        createSlot: _storage.imageGenSettings.imageGenModel,
        editSlot: _storage.imageGenSettings.imageGenEditModel,
        hostModel: remoteAccount == null
            ? ''
            : _storage.imageGenSettings.remoteImageModelFor(remoteAccount.url, edit: intent == StudioIntent.edit),
        attachedRefCount: (referenceImage != null && referenceImage.isNotEmpty) ? 1 : 0,
      );
      if (plan.model.clearEditSlot) {
        await _storage.imageGenSettings.setImageGenEditModel('');
      }
      if (plan.model.clearCreateSlot) {
        await _storage.imageGenSettings.setImageGenModel('');
      }
      final stop = plan.stopMessage;
      if (stop != null) {
        _status.statusMessage = stop;
        _status.endGenerationLock();
        _status.notify();
        return null;
      }
      final refModelName = plan.model.model;
      final refCapability = plan.capability;
      final refRole = plan.role;

      if (plan.backend == ImageGenBackend.a1111 || plan.backend == ImageGenBackend.drawThings) {
        final isDrawThings = plan.backend == ImageGenBackend.drawThings;

        if (isDrawThings) {
          _status.statusMessage = 'Connecting to Draw Things...';
          _status.notify();

          final modelCheckpoint = refModelName;
          if (modelCheckpoint.isNotEmpty && !modelCheckpoint.toLowerCase().contains('.')) {}

          try {
            final grpcService = _clients.drawThingsGrpc;
            final imageSize = size ?? _storage.imageGenSettings.imageGenSize;
            final (width, height) = parseImageGenSize(imageSize);
            final steps = _storage.imageGenSettings.imageGenSteps;
            final cfgScale = _storage.imageGenSettings.imageGenCfgScale;
            final effectiveSeed = seed ?? _storage.imageGenSettings.imageGenSeed;

            final sampler = _storage.imageGenSettings.drawThingsSampler;
            final shift = _storage.imageGenSettings.drawThingsShift;
            final strength = denoise ?? _storage.imageGenSettings.imageGenDenoise;
            final seedMode = _storage.imageGenSettings.drawThingsSeedMode;
            final teaCache = _storage.imageGenSettings.drawThingsTeaCache;
            final cfgZeroStar = _storage.imageGenSettings.drawThingsCfgZeroStar;
            final dtLoras = [
              for (final slot in _storage.imageGenSettings.activeImageGenLoras)
                {'file': slot.file, 'weight': slot.weight},
            ];
            final dt = drawThingsGenerationKnobs(
              role: refRole,
              createSteps: steps,
              createCfg: cfgScale,
              createSampler: sampler,
              createShift: shift,
              createSeedMode: seedMode,
              createStrength: strength,
              editSteps: _storage.imageGenSettings.editSteps,
              editCfg: _storage.imageGenSettings.editCfgScale,
              editSampler: _storage.imageGenSettings.editSampler,
              editShift: _storage.imageGenSettings.editShift,
              editSeedMode: _storage.imageGenSettings.editSeedMode,
              editStrength: editStrength,
            );
            if (refRole == ImageReferenceRole.editConditioning) {
              _status.statusMessage = refCapability.editKind == EditModelKind.kontext
                  ? 'Editing with Flux Kontext...'
                  : 'Editing with Qwen-Image-Edit...';
              _status.notify();
            }

            imageBytes = await generateViaDrawThingsGrpc(
              grpcService: grpcService,
              prompt: prompt,
              negativePrompt: negativePrompt,
              model: modelCheckpoint,
              width: width,
              height: height,
              steps: dt.steps,
              cfgScale: dt.cfg,
              seed: effectiveSeed,
              strength: dt.strength,
              shift: dt.shift,
              sampler: dt.sampler,
              seedMode: dt.seedMode,
              teaCache: teaCache,
              cfgZeroStar: cfgZeroStar,
              loras: dtLoras,
              referenceImage: referenceImage,
              onProgress: (step, total) => _status.updateGenProgress(total > 0 ? (step / total).clamp(0.0, 1.0) : null),
            );
          } catch (e) {
            final msg = e.toString();
            const genMarker = 'Generation error from CLI: ';
            final idx = msg.indexOf(genMarker);
            String safe;
            if (idx >= 0) {
              var detail = msg.substring(idx + genMarker.length).trim();
              detail = detail.split('\n').first.trim();
              if (detail.isEmpty || detail == 'null') {
                detail =
                    'the backend rejected the request '
                    '(often an incompatible LoRA or model for editing).';
              }
              if (detail.length > 240) detail = '${detail.substring(0, 240)}…';
              safe = 'Draw Things couldn’t generate: $detail';
            } else if (msg.contains('libfpzip')) {
              safe = Platform.isMacOS
                  ? 'Draw Things pictures can’t be unpacked — this copy of '
                        'Front Porch AI is missing its image decoder. '
                        'Reinstalling usually fixes it; until then, pick '
                        'another image backend.'
                  : 'Draw Things pictures can only be unpacked on macOS. '
                        'Front Porch AI on ${Platform.operatingSystem} can '
                        'talk to Draw Things but can’t turn its output into '
                        'an image — use ComfyUI or Automatic1111 instead.';
            } else if (msg.contains('CLI returned no parseable') ||
                msg.contains('connect') ||
                msg.contains('gRPC') ||
                msg.contains('timed out')) {
              safe =
                  'Draw Things generation failed. Check that the gRPC server is enabled in Draw Things and the host/port are correct.';
            } else {
              safe = 'Draw Things connection or generation failed.';
            }
            _status.statusMessage = safe;
            debugPrint('ImageGen: Draw Things error: $e');
            _status.endGenerationLock();
            _status.notify();
            return null;
          }
        } else {
          final localUrl = _storage.imageGenSettings.localImageGenUrl;
          if (localUrl.isEmpty) {
            _status.statusMessage = 'No local server URL configured.';
            _status.endGenerationLock();
            _status.notify();
            return null;
          }
          final imageSize = size ?? _storage.imageGenSettings.imageGenSize;
          final modelCheckpoint = refModelName;
          imageBytes = await generateViaA1111(
            status: _status,
            lastLoadedCheckpoint: _admin.lastLoadedCheckpoint,
            switchLocalModel: _switchLocalModel,
            baseUrl: localUrl,
            prompt: prompt,
            negativePrompt: negativePrompt,
            size: imageSize,
            modelCheckpoint: modelCheckpoint,
            switchModelFirst: modelCheckpoint.isNotEmpty,
            loras: _storage.imageGenSettings.activeImageGenLoras,
            steps: _storage.imageGenSettings.imageGenSteps,
            cfgScale: _storage.imageGenSettings.imageGenCfgScale,
            samplerName: _storage.imageGenSettings.imageGenSampler,
            scheduler: _storage.imageGenSettings.imageGenScheduler,
            seed: seed ?? _storage.imageGenSettings.imageGenSeed,
            referenceImage: referenceImage,
            denoise: denoise ?? _storage.imageGenSettings.imageGenDenoise,
          );
        }
      } else if (plan.backend == ImageGenBackend.comfyUi) {
        _status.statusMessage = 'Connecting to ComfyUI...';
        _status.notify();
        try {
          imageBytes = await generateViaComfy(
            storage: _storage,
            clients: _clients,
            status: _status,
            prompt: prompt,
            negativePrompt: negativePrompt,
            size: size,
            refModelName: refModelName,
            referenceImage: referenceImage,
            seed: seed,
            denoise: denoise,
            editStrength: editStrength,
            refRole: refRole,
          );
        } catch (e) {
          final msg = e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
          _status.statusMessage =
              e is ComfyRunCancelled ||
                  e is ComfyGraphNotReady ||
                  e is ComfyLoaderUpdateNeeded ||
                  msg.startsWith('ComfyUI') ||
                  msg.contains('model')
              ? msg
              : 'ComfyUI generation failed. Check that ComfyUI is running and '
                    'the URL is correct.';
          debugPrint('ImageGen: ComfyUI error: $e');
          _status.endGenerationLock();
          _status.notify();
          return null;
        }
      } else if (plan.backend == ImageGenBackend.remote) {
        final account = _clients.remoteAccount;
        if (account.key.isEmpty) {
          _status.statusMessage = 'No API key configured.';
          _status.endGenerationLock();
          _status.notify();
          return null;
        }

        final imageModel = refModelName;
        if (imageModel.isEmpty) {
          _status.statusMessage = 'No image model selected.';
          _status.endGenerationLock();
          _status.notify();
          return null;
        }

        final imageSize = size ?? _storage.imageGenSettings.imageGenSize;
        final apiUrl = account.url;
        final apiKey = account.key;

        final remoteEdit = refRole == ImageReferenceRole.editConditioning && referenceImage != null;
        if (remoteEdit) {
          _status.statusMessage = 'Editing with $imageModel...';
          _status.notify();
        }
        final image = _storage.imageGenSettings;
        if (remoteApiUrlIsXai(apiUrl)) {
          imageBytes = await generateViaXai(
            apiUrl: apiUrl,
            apiKey: apiKey,
            model: imageModel,
            prompt: prompt,
            aspectRatio: xaiAspectOrSize(image.imageXaiAspect, imageSize),
            resolution: xaiResolutionOr(image.imageXaiResolution),
            editImage: remoteEdit ? referenceImage : null,
          );
        } else if (isOpenRouterStyle(apiUrl)) {
          imageBytes = await generateViaOpenRouter(
            apiUrl: apiUrl,
            apiKey: apiKey,
            model: imageModel,
            prompt: prompt,
            size: imageSize,
            editImage: remoteEdit ? referenceImage : null,
          );
        } else {
          imageBytes = await generateViaOpenAICompat(
            apiUrl: apiUrl,
            apiKey: apiKey,
            model: imageModel,
            prompt: prompt,
            negativePrompt: negativePrompt,
            size: size ?? _nanoSize(imageModel, imageSize),
            editImage: remoteEdit ? referenceImage : null,
          );
        }
      } else {
        _status.statusMessage = 'This image backend is not available.';
        _status.endGenerationLock();
        _status.notify();
        return null;
      }

      _status.lastGeneratedImage = imageBytes;
      if (!fromPack) _keepOnRecent(imageBytes, prompt, intent);
      _status.statusMessage = 'Image generated successfully.';
      debugPrint('ImageGen: Returning ${imageBytes.length} bytes');
      _status.notify();
      return imageBytes;
    } catch (e) {
      final msg = e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
      _status.statusMessage = msg.startsWith('Remote image timed out') ? msg : 'Generation failed: $e';
      _status.notify();
      return null;
    } finally {
      _status.endGenerationLock();
      _status.genProgress = null;
      _status.genPreview = null;
      _status.notify();
    }
  }

  void _keepOnRecent(Uint8List bytes, String prompt, StudioIntent intent) {
    try {
      keepGeneratedPicture(
        _storage,
        bytes,
        prompt: prompt,
        edit: intent == StudioIntent.edit,
        source: currentImageSource, // the asking screen's withImageSource
      );
    } catch (e) {
      debugPrint('ImageGen: could not keep the picture on Recent: $e');
    }
  }

  String _nanoSize(String model, String studioSize) {
    final picked = remoteSizeFor(
      _clients.remoteModelById(model),
      _storage.imageGenSettings.remoteSizeFor(model),
      studioSize,
    );
    return picked.isEmpty ? studioSize : picked;
  }
}
