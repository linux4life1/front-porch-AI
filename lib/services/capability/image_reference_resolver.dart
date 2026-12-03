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

import 'package:front_porch_ai/services/capability/image_reference_role.dart';
import 'package:front_porch_ai/services/image/image.dart';
import 'package:front_porch_ai/services/storage/settings/image_gen_settings.dart';

class ImageReferenceResolver {
  const ImageReferenceResolver._();

  static ImageReferenceCapability resolveForBackend({required ImageGenBackend backend, required String modelName}) {
    switch (backend) {
      case ImageGenBackend.a1111:
        return resolveCapability(modelName: modelName, backendSupportsImg2img: true, backendEditMaxImages: 0);
      case ImageGenBackend.drawThings:
        return resolveCapability(
          modelName: modelName,
          backendSupportsImg2img: true,
          backendEditMaxImages: kDrawThingsEditMaxImages,
        );
      case ImageGenBackend.comfyUi:
        return const ImageReferenceCapability(
          supportsEdit: true,
          editMaxImages: 1,
          supportsImg2img: true,
          editKind: EditModelKind.generic,
        );
      case ImageGenBackend.remote:
        return resolveCapability(
          modelName: modelName,
          backendSupportsImg2img: false,
          backendEditMaxImages: 1,
          useRemoteAllowlist: true,
        );
    }
  }

  static bool packEditMode(ImageGenSettings settings, {Map<String, dynamic>? liveTemplate}) {
    final backend = ImageGenBackend.fromKey(settings.imageGenBackend);
    var modelName = settings.imageGenEditModel;
    if (backend == ImageGenBackend.remote) {
      final picked = pickRemoteImageModelId(
        slotModel: modelName,
        hostModel: settings.remoteImageModelFor(settings.imageRemoteApiUrl, edit: true),
      );
      if (picked == null) return false;
      modelName = picked;
    }
    var editMode = resolveForBackend(backend: backend, modelName: modelName).supportsEdit;
    if (editMode && backend == ImageGenBackend.comfyUi) {
      editMode = comfyEditReady(
        workflowId: settings.comfyEditWorkflowId,
        uploadedWorkflowJson: settings.comfyEditUploadedWorkflow,
        modelChoices: settings.comfyEditModelChoices,
        liveTemplate: liveTemplate,
      );
    }
    return editMode;
  }
}
