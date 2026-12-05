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

enum ImageGenMode { customPrompt, characterPortrait, userAvatar }

enum ImageGenBackend {
  remote,
  a1111,
  drawThings,
  comfyUi;

  static ImageGenBackend fromKey(String key) {
    switch (key) {
      case 'a1111':
        return ImageGenBackend.a1111;
      case 'drawthings':
        return ImageGenBackend.drawThings;
      case 'comfyui':
        return ImageGenBackend.comfyUi;
      default:
        return ImageGenBackend.remote;
    }
  }

  String get key {
    switch (this) {
      case ImageGenBackend.a1111:
        return 'a1111';
      case ImageGenBackend.drawThings:
        return 'drawthings';
      case ImageGenBackend.comfyUi:
        return 'comfyui';
      case ImageGenBackend.remote:
        return 'remote';
    }
  }

  String get label {
    switch (this) {
      case ImageGenBackend.a1111:
        return 'AUTOMATIC1111';
      case ImageGenBackend.drawThings:
        return 'Draw Things';
      case ImageGenBackend.comfyUi:
        return 'ComfyUI';
      case ImageGenBackend.remote:
        return 'Remote API';
    }
  }
}

class ImageModelInfo {
  final String id;
  final String name;

  final bool isPaid;

  final String? pricingInfo;

  final List<String> resolutions;

  final Map<String, double> pricePerImage;

  final bool canEdit;

  const ImageModelInfo({
    required this.id,
    this.name = '',
    this.isPaid = true,
    this.pricingInfo,
    this.resolutions = const [],
    this.pricePerImage = const {},
    this.canEdit = false,
  });

  ImageModelInfo copyWith({bool? isPaid}) => ImageModelInfo(
    id: id,
    name: name,
    isPaid: isPaid ?? this.isPaid,
    pricingInfo: pricingInfo,
    resolutions: resolutions,
    pricePerImage: pricePerImage,
    canEdit: canEdit,
  );

  String get displayName => name.isNotEmpty ? name : id;

  String get description {
    if (pricingInfo != null && pricingInfo!.isNotEmpty) {
      return '$displayName — $pricingInfo';
    }
    return displayName;
  }
}

final _bundledCatalogs = Expando<bool>('bundled image catalog');

List<ImageModelInfo> bundledImageModels(Iterable<ImageModelInfo> models) {
  final copy = List<ImageModelInfo>.from(models);
  _bundledCatalogs[copy] = true;
  return copy;
}

bool isBundledImageCatalog(List<ImageModelInfo> models) => _bundledCatalogs[models] ?? false;
