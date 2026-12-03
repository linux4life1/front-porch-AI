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

enum ModelFamily {
  sd15,
  sdxl,
  pony,
  sd3,
  flux,
  qwen,
  zImage,
  kontext,
  unknown;

  String get label {
    switch (this) {
      case ModelFamily.sd15:
        return 'SD1.5';
      case ModelFamily.sdxl:
        return 'SDXL';
      case ModelFamily.pony:
        return 'Pony';
      case ModelFamily.sd3:
        return 'SD3';
      case ModelFamily.flux:
        return 'Flux';
      case ModelFamily.qwen:
        return 'Qwen';
      case ModelFamily.zImage:
        return 'Z-Image';
      case ModelFamily.kontext:
        return 'Kontext';
      case ModelFamily.unknown:
        return '?';
    }
  }
}

enum LoraCompat { match, likely, certain, unknown }

class LoraOption {
  final String name;
  final ModelFamily family;
  final bool familyFromMetadata;

  final String dtVersion;

  const LoraOption(this.name, this.family, {this.familyFromMetadata = false, this.dtVersion = ''});
}

bool isQwenImage21(String name) {
  final s = name.toLowerCase();
  if (!s.contains('qwen')) return false;
  return s.contains('2.1') || s.contains('2_1');
}

class ImageModelFamily {
  ImageModelFamily._();

  static final RegExp _kontext = RegExp(r'kontext');
  static final RegExp _zImage = RegExp(r'z[ _-]?image');
  static final RegExp _qwen = RegExp(r'qwen');
  static final RegExp _flux = RegExp(r'flux');
  static final RegExp _sd3 = RegExp(r'(^|[^a-z0-9])sd[ _-]?3($|[^0-9])|stable[ _-]?diffusion[ _-]?3');
  static final RegExp _pony = RegExp(r'pony');
  static final RegExp _sdxl = RegExp(r'sd[ _-]?xl|xl(?![a-z])|illustrious|noobai|noob[ _-]?ai|animagine');
  static final RegExp _sd15 = RegExp(
    r'sd[ _-]?1\.?5|(^|[^0-9])1\.5($|[^0-9])|(^|[^a-z0-9])v?1[.\-_]?5($|[^0-9])|sd[ _-]?v?1(?![0-9])',
  );

  static ModelFamily detectFromName(String name) {
    final s = name.toLowerCase();
    if (_kontext.hasMatch(s)) return ModelFamily.kontext;
    if (_zImage.hasMatch(s)) return ModelFamily.zImage;
    if (_qwen.hasMatch(s)) return ModelFamily.qwen;
    if (_flux.hasMatch(s)) return ModelFamily.flux;
    if (_sd3.hasMatch(s)) return ModelFamily.sd3;
    if (_pony.hasMatch(s)) return ModelFamily.pony;
    if (_sdxl.hasMatch(s)) return ModelFamily.sdxl;
    if (_sd15.hasMatch(s)) return ModelFamily.sd15;
    return ModelFamily.unknown;
  }

  static ModelFamily familyFromDrawThingsVersion(String version) {
    final s = version.trim().toLowerCase();
    if (s.isEmpty) return ModelFamily.unknown;
    if (s.contains('kontext')) return ModelFamily.kontext;
    if (s.contains('z_image') || s.contains('z-image') || s.contains('zimage')) {
      return ModelFamily.zImage;
    }
    if (s.contains('qwen')) return ModelFamily.qwen;
    if (s.contains('flux')) return ModelFamily.flux;
    if (s.contains('pony')) return ModelFamily.pony;
    if (s.contains('sdxl') || s.contains('illustrious')) {
      return ModelFamily.sdxl;
    }
    if (s.contains('sd3')) return ModelFamily.sd3;
    if (s == 'v1' || s.contains('sd15') || s.contains('sd_v1') || s.contains('sd1')) {
      return ModelFamily.sd15;
    }
    return ModelFamily.unknown;
  }

  static bool shownInMainList({
    required ModelFamily lora,
    required ModelFamily checkpoint,
    required bool metadataBacked,
  }) {
    final compat = compatibility(lora, checkpoint, metadataBacked: metadataBacked);
    if (checkpoint == ModelFamily.unknown) return shownInPicker(compat);
    if (compat == LoraCompat.match) return true;
    final ponyPair =
        (lora == ModelFamily.pony && checkpoint == ModelFamily.sdxl) ||
        (lora == ModelFamily.sdxl && checkpoint == ModelFamily.pony);
    return compat == LoraCompat.likely && ponyPair;
  }

  static ModelFamily detectFromMetadata(Map<String, dynamic> metadata) {
    final dtBase = metadata['dt_base_model']?.toString() ?? '';
    if (dtBase.trim().isNotEmpty) {
      return familyFromDrawThingsVersion(dtBase);
    }
    final ver = (metadata['ss_base_model_version'] ?? '').toString().toLowerCase();
    final arch = (metadata['modelspec.architecture'] ?? '').toString().toLowerCase();
    final s = '$ver $arch';
    if (s.trim().isEmpty) return ModelFamily.unknown;
    if (s.contains('kontext')) return ModelFamily.kontext;
    if (s.contains('z-image') || s.contains('z_image') || s.contains('zimage')) {
      return ModelFamily.zImage;
    }
    if (s.contains('qwen')) return ModelFamily.qwen;
    if (s.contains('flux')) return ModelFamily.flux;
    if (s.contains('sd3') || s.contains('stable-diffusion-3') || s.contains('stable_diffusion_3')) {
      return ModelFamily.sd3;
    }
    if (s.contains('xl')) return ModelFamily.sdxl;
    if (s.contains('sd_v1') ||
        s.contains('sd-v1') ||
        s.contains('sd1') ||
        s.contains('stable-diffusion-v1') ||
        s.contains('v1-5') ||
        s.contains('v1.5')) {
      return ModelFamily.sd15;
    }
    return ModelFamily.unknown;
  }

  static LoraOption classifyLora(String name, {Map<String, dynamic>? metadata}) {
    final nameFam = detectFromName(name);
    final metaFam = metadata != null ? detectFromMetadata(metadata) : ModelFamily.unknown;
    final dtVersion = (metadata?['dt_base_model'] ?? '').toString().trim();
    if (nameFam == ModelFamily.pony) {
      return LoraOption(name, ModelFamily.pony, familyFromMetadata: false, dtVersion: dtVersion);
    }
    if (metaFam != ModelFamily.unknown) {
      return LoraOption(name, metaFam, familyFromMetadata: true, dtVersion: dtVersion);
    }
    return LoraOption(name, nameFam, familyFromMetadata: false, dtVersion: dtVersion);
  }

  static LoraCompat compatibility(ModelFamily lora, ModelFamily checkpoint, {required bool metadataBacked}) {
    if (lora == ModelFamily.unknown || checkpoint == ModelFamily.unknown) {
      return LoraCompat.unknown;
    }
    if (lora == checkpoint) return LoraCompat.match;
    final ponyPair =
        (lora == ModelFamily.pony && checkpoint == ModelFamily.sdxl) ||
        (lora == ModelFamily.sdxl && checkpoint == ModelFamily.pony);
    if (ponyPair) return LoraCompat.likely;
    return metadataBacked ? LoraCompat.certain : LoraCompat.likely;
  }

  static bool shownInPicker(LoraCompat compat) => compat != LoraCompat.certain;
}
