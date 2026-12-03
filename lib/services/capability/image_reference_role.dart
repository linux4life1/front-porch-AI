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

library;

enum ImageReferenceRole { none, img2imgDenoise, editConditioning, unsupported }

enum EditModelKind { none, qwenEdit, kontext, generic }

enum StudioIntent { create, edit }

const int kQwenEditMaxImages = 3;
const int kKontextEditMaxImages = 1;

const int kDrawThingsEditMaxImages = 1;

class ImageReferenceCapability {
  final bool supportsEdit;

  final int editMaxImages;

  final bool supportsImg2img;

  final EditModelKind editKind;

  final String? degradeReason;

  const ImageReferenceCapability({
    required this.supportsEdit,
    required this.editMaxImages,
    required this.supportsImg2img,
    required this.editKind,
    this.degradeReason,
  });

  @override
  bool operator ==(Object other) =>
      other is ImageReferenceCapability &&
      other.supportsEdit == supportsEdit &&
      other.editMaxImages == editMaxImages &&
      other.supportsImg2img == supportsImg2img &&
      other.editKind == editKind &&
      other.degradeReason == degradeReason;

  @override
  int get hashCode => Object.hash(supportsEdit, editMaxImages, supportsImg2img, editKind, degradeReason);

  @override
  String toString() =>
      'ImageReferenceCapability(edit: $supportsEdit x$editMaxImages, '
      'img2img: $supportsImg2img, kind: $editKind'
      '${degradeReason == null ? '' : ', why: $degradeReason'})';
}

EditModelKind detectEditModel(String modelName) {
  final s = modelName.toLowerCase();
  if (s.contains('kontext')) return EditModelKind.kontext;
  if (s.contains('qwen') && _qwenImageEditRe.hasMatch(s)) {
    return EditModelKind.qwenEdit;
  }
  return EditModelKind.none;
}

bool looksLikeEditModel(String modelName) {
  if (modelName.trim().isEmpty) return false;
  if (detectEditModel(modelName) != EditModelKind.none) return true;
  if (remoteEditSpec(modelName) != null) return true;
  final s = modelName.toLowerCase();
  return s.contains('inpaint') || s.contains('instruct');
}

final RegExp _qwenImageEditRe = RegExp(r'image[-_ ]?edit(?![a-z])');

const Map<String, ({EditModelKind kind, int maxImages})> _remoteEditModels = {
  'qwen-image-max-edit': (kind: EditModelKind.qwenEdit, maxImages: kQwenEditMaxImages),
  'gpt-image-2': (kind: EditModelKind.generic, maxImages: 16),
  'glm-image-edit': (kind: EditModelKind.generic, maxImages: 1),
  'bria-fibo-edit': (kind: EditModelKind.generic, maxImages: 1),
};

final RegExp _editSegmentRe = RegExp(r'(?:^|[-_/])edit(?:[-_/]|$)');

bool looksLikeLocalImageModel(String modelId) {
  final s = modelId.trim();
  if (s.isEmpty) return false;
  final lower = s.toLowerCase();
  if (lower.contains(r'\') || lower.startsWith('\\\\')) return true;
  if (lower.startsWith('file:')) return true;
  if (lower.startsWith('~/') || lower.startsWith('/')) return true;
  if (RegExp(r'^[a-z]:[\\/]').hasMatch(lower)) return true;
  return RegExp(r'\.(ckpt|safetensors|sft|pt|pth)(?:\b|$)').hasMatch(lower);
}

({EditModelKind kind, int maxImages})? remoteEditSpec(String modelId) {
  if (looksLikeLocalImageModel(modelId)) return null;
  final id = modelId.trim().toLowerCase();
  final hit = _remoteEditModels[id];
  if (hit != null) return hit;
  if (_editSegmentRe.hasMatch(id)) {
    return (kind: EditModelKind.generic, maxImages: 1);
  }
  return null;
}

int _modelCapForKind(EditModelKind kind) {
  switch (kind) {
    case EditModelKind.qwenEdit:
      return kQwenEditMaxImages;
    case EditModelKind.kontext:
      return kKontextEditMaxImages;
    case EditModelKind.generic:
      return 1;
    case EditModelKind.none:
      return 0;
  }
}

ImageReferenceCapability resolveCapability({
  required String modelName,
  required bool backendSupportsImg2img,
  required int backendEditMaxImages,
  bool useRemoteAllowlist = false,
  bool requireComfyEditNodes = false,
  bool comfyEditNodesAvailable = false,
  String? backendEditUnavailableReason,
}) {
  final EditModelKind kind;
  final int modelCap;
  if (useRemoteAllowlist) {
    final spec = remoteEditSpec(modelName);
    kind = spec?.kind ?? EditModelKind.none;
    modelCap = spec?.maxImages ?? 0;
  } else {
    kind = detectEditModel(modelName);
    modelCap = _modelCapForKind(kind);
  }

  final editMax = modelCap < backendEditMaxImages ? modelCap : backendEditMaxImages;
  final nodesOk = !requireComfyEditNodes || comfyEditNodesAvailable;
  final supportsEdit = kind != EditModelKind.none && editMax > 0 && nodesOk;

  String? reason;
  if (!supportsEdit) {
    if (kind == EditModelKind.none) {
      reason =
          'This model can’t do precise edits. Switch to a Qwen-Image-Edit or '
          'Flux Kontext model, or use Create.';
    } else if (requireComfyEditNodes && !comfyEditNodesAvailable) {
      reason =
          'ComfyUI is missing the edit nodes for this model. Install them, or '
          'use Create.';
    } else {
      reason =
          backendEditUnavailableReason ??
          'This backend can’t run edit models. Try Draw Things, ComfyUI, or a '
              'remote edit model — or use Create.';
    }
  }

  return ImageReferenceCapability(
    supportsEdit: supportsEdit,
    editMaxImages: supportsEdit ? editMax : 0,
    supportsImg2img: backendSupportsImg2img,
    editKind: kind,
    degradeReason: reason,
  );
}

ImageReferenceRole routeReference({
  required StudioIntent intent,
  required int attachedRefCount,
  required ImageReferenceCapability cap,
}) {
  if (intent == StudioIntent.edit) {
    if (!cap.supportsEdit) return ImageReferenceRole.unsupported;
    return attachedRefCount >= 1 ? ImageReferenceRole.editConditioning : ImageReferenceRole.none;
  }
  if (attachedRefCount >= 1 && cap.supportsImg2img) {
    return ImageReferenceRole.img2imgDenoise;
  }
  return ImageReferenceRole.none;
}
