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

import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:flutter/widgets.dart';

import 'package:front_porch_ai/ui/widgets/widgets.dart';
import 'package:front_porch_ai/utils/utils.dart';

Future<Uint8List?> pickImageBytes(BuildContext context) async {
  final result = await GuardedPicker.pickFiles(
    context,
    category: PickerPrefs.catImage,
    type: FileType.image,
    allowMultiple: false,
  );
  return _firstBytes(result);
}

Future<Uint8List?> pickZipBytes(BuildContext context) async {
  final result = await GuardedPicker.pickFiles(
    context,
    category: PickerPrefs.catImport,
    type: FileType.custom,
    allowedExtensions: ['zip'],
    allowMultiple: false,
  );
  return _firstBytes(result);
}

Future<Uint8List?> _firstBytes(FilePickerResult? result) async {
  return result?.firstBytes();
}

class SpritePackEntry {
  const SpritePackEntry(this.bytes, this.emotion);
  final Uint8List bytes;
  final String emotion;
}

class SpritePackResult {
  const SpritePackResult(this.entries, this.unrecognized);
  final List<SpritePackEntry> entries;
  final int unrecognized;
}

class SpritePackTooLarge implements Exception {
  const SpritePackTooLarge();
}

SpritePackResult decodeSpritePack(Uint8List zipBytes, {int? maxUnpackedBytes}) {
  const imageExts = {'png', 'jpg', 'jpeg', 'webp', 'gif'};
  final entries = <SpritePackEntry>[];
  var unrecognized = 0;

  final archive = ZipDecoder().decodeBytes(zipBytes);
  if (maxUnpackedBytes != null) {
    var declared = 0;
    for (final entry in archive) {
      if (!entry.isFile) continue;
      declared += entry.size;
      if (declared > maxUnpackedBytes) throw const SpritePackTooLarge();
    }
  }
  var read = 0;
  for (final entry in archive) {
    if (!entry.isFile) continue;
    final name = entry.name.split('/').last.split(r'\').last;
    final ext = name.split('.').last.toLowerCase();
    if (!imageExts.contains(ext)) continue;

    final base = name.replaceAll(RegExp(r'\.\w+$'), '').toLowerCase();
    String? emotion;
    for (final label in EmotionLabels.all) {
      if (base == label || base.startsWith('$label-') || base.startsWith('$label.') || base.startsWith('${label}_')) {
        emotion = label;
        break;
      }
    }
    final data = entry.content as Uint8List?;
    if (maxUnpackedBytes != null && data != null) {
      read += data.length;
      if (read > maxUnpackedBytes) throw const SpritePackTooLarge();
    }
    if (emotion == null || data == null) {
      unrecognized++;
      continue;
    }
    entries.add(SpritePackEntry(data, emotion));
  }
  return SpritePackResult(entries, unrecognized);
}
