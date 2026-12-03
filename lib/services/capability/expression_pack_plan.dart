// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/services/capability/image_reference_resolver.dart';
import 'package:front_porch_ai/services/comfy_ui_service.dart';
import 'package:front_porch_ai/services/image/image.dart';
import 'package:front_porch_ai/services/storage_service.dart';

enum PackMode { edit, img2img }

class PackPlan {
  const PackPlan.edit() : mode = PackMode.edit, refusal = null;
  const PackPlan.img2img() : mode = PackMode.img2img, refusal = null;
  const PackPlan.refused(String this.refusal) : mode = null;

  final PackMode? mode;

  final String? refusal;

  bool get canStart => refusal == null;
  bool get edit => mode == PackMode.edit;
}

Future<PackPlan> planExpressionPack(StorageService storage, {ComfyUiService? comfy, City96Gate? gate}) async {
  final settings = storage.imageGenSettings;
  final backend = ImageGenBackend.fromKey(settings.imageGenBackend);
  if (backend == ImageGenBackend.comfyUi) {
    final report = await checkStudioReady(settings: settings, edit: true, comfy: comfy, gate: gate);
    return report.ready
        ? const PackPlan.edit()
        : PackPlan.refused(packNotReadyMessage(report.readiness, settings.comfyUiUrl));
  }
  if (backend == ImageGenBackend.remote) {
    final account = resolveImageStudioRemoteAccount(
      imageRemoteApiUrl: settings.imageRemoteApiUrl,
      chatRemoteApiUrl: storage.backendSettings.remoteApiUrl,
      keyFor: storage.backendSettings.remoteApiKeyFor,
    );
    await sanitizeRemoteImageSlot(image: settings, hostUrl: account.url, editScoped: true);
    return ImageReferenceResolver.packEditMode(settings)
        ? const PackPlan.edit()
        : const PackPlan.refused(kRemotePackNeedsEditModel);
  }
  return ImageReferenceResolver.packEditMode(settings) ? const PackPlan.edit() : const PackPlan.img2img();
}

const String kRemotePackNeedsEditModel =
    'On a remote API the pack generates through the provider\'s image-edit '
    'endpoint, so it needs an edit model (for example qwen-image-max-edit or '
    'qwen-image-2.1/edit), not a Comfy or A1111 checkpoint left in the Edit '
    'slot. Pick one in Image Studio → Edit, or switch to a local backend.';

String packNotReadyMessage(StudioReadiness readiness, String comfyUrl) {
  final why = switch (readiness.kind) {
    StudioReady.unreachable => 'ComfyUI can’t be reached at $comfyUrl',
    StudioReady.missingNodeClass => 'ComfyUI is missing the ${readiness.missingClass} node',
    StudioReady.needsUnetGraph => 'a GGUF file needs a diffusion graph',
    StudioReady.needsLoaderUpdate || StudioReady.needsComfyRestart => readiness.message ?? kCity96NeedsUpdate,
    StudioReady.missingFile => 'a model file it needs is not chosen or not installed',
    StudioReady.loraMismatch => 'a LoRA does not match its model',
    StudioReady.ready => '',
  };
  return 'An expression pack on ComfyUI runs your Edit graph, and it is not '
      'ready: $why. Set it up in Image Studio → Edit. A pack is never made '
      'with the Create graph instead.';
}
