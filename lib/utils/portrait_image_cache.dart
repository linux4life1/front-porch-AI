// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'package:flutter/painting.dart';

const kPortraitGridDecodeWidth = 512;
const kPortraitGalleryDecodeWidth = 384;
const kPortraitMontageDecodeWidth = 256;

const kPortraitAvatarDecodeWidth = kPortraitMontageDecodeWidth;

ImageProvider portraitAvatarImage(File file, {int width = kPortraitAvatarDecodeWidth}) =>
    ResizeImage(FileImage(file), width: width);

Future<void> evictPortraitImage(File file) async {
  final image = FileImage(file);
  await image.evict();
  for (final width in [
    kPortraitGridDecodeWidth,
    kPortraitGalleryDecodeWidth,
    kPortraitMontageDecodeWidth, // also kPortraitAvatarDecodeWidth
  ]) {
    await ResizeImage(image, width: width).evict();
  }
}
