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

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class GgufVisionInfo {
  final String architecture;

  final bool hasEmbeddedProjector;

  final bool isMultimodal;

  const GgufVisionInfo({required this.architecture, required this.hasEmbeddedProjector, required this.isMultimodal});

  bool get needsExternalProjector => isMultimodal && !hasEmbeddedProjector;

  bool get isTextOnly => !isMultimodal;
}

class GgufVisionParser {
  static const Set<String> alwaysMultimodalArches = {
    'clip',
    'mllama',
    'qwen2vl',
    'qwen2.5vl',
    'qwen25vl',
    'qwen3vl',
    'pixtral',
    'idefics3',
    'smolvlm',
    'llava',
    'llava_next',
    'minicpmv',
    'mobilevlm',
    'internvl',
    'cohere2vision',
  };

  static const List<String> _visionTensorMarkers = [
    'v.blk',
    'mm.',
    'vision_tower',
    'multi_modal_projector',
    'mmproj',
    'vision_model',
    'vision.',
  ];

  static Future<GgufVisionInfo?> getVisionInfo(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) return null;

    final raf = await file.open(mode: FileMode.read);
    try {
      final bytes = await raf.read(4 * 1024 * 1024);
      return _detect(bytes);
    } catch (_) {
      return null;
    } finally {
      await raf.close();
    }
  }

  static GgufVisionInfo? _detect(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    int offset = 0;

    if (bytes.length < 4) return null;
    if (utf8.decode(bytes.sublist(0, 4), allowMalformed: true) != 'GGUF') {
      return null;
    }
    offset += 4;

    if (offset + 4 > bytes.length) return null;
    final version = data.getUint32(offset, Endian.little);
    offset += 4;
    if (version > 3) return null;

    if (offset + 8 > bytes.length) return null;
    final tensorCount = data.getUint64(offset, Endian.little);
    offset += 8;

    if (offset + 8 > bytes.length) return null;
    final kvCount = data.getUint64(offset, Endian.little);
    offset += 8;

    String arch = '';
    bool hasClipKey = false;
    bool hasVisionKey = false;
    bool overflowed = false;

    for (var i = 0; i < kvCount; i++) {
      if (offset + 8 > bytes.length) {
        overflowed = true;
        break;
      }
      final keyLen = data.getUint64(offset, Endian.little).toInt();
      offset += 8;
      if (offset + keyLen > bytes.length) {
        overflowed = true;
        break;
      }
      final key = utf8.decode(bytes.sublist(offset, offset + keyLen), allowMalformed: true).toLowerCase();
      offset += keyLen;

      if (offset + 4 > bytes.length) {
        overflowed = true;
        break;
      }
      final valType = data.getUint32(offset, Endian.little);
      offset += 4;

      String? stringValue;
      try {
        final read = _skipValue(data, bytes, offset, valType);
        offset = read.$1;
        stringValue = read.$2;
      } catch (_) {
        overflowed = true;
        break;
      }

      if (key.startsWith('clip.')) hasClipKey = true;
      if (key.contains('.vision.') || key.contains('vision_')) {
        hasVisionKey = true;
      }
      if (key == 'general.architecture' && stringValue != null) {
        arch = stringValue.toLowerCase().trim();
      }
    }

    bool hasVisionTensor = false;
    if (!overflowed) {
      for (var i = 0; i < tensorCount; i++) {
        if (offset + 8 > bytes.length) break;
        final nameLen = data.getUint64(offset, Endian.little).toInt();
        offset += 8;
        if (nameLen < 0 || offset + nameLen > bytes.length) break;
        final name = utf8.decode(bytes.sublist(offset, offset + nameLen), allowMalformed: true).toLowerCase();
        offset += nameLen;

        if (!hasVisionTensor && _visionTensorMarkers.any((m) => name.contains(m))) {
          hasVisionTensor = true;
        }

        if (offset + 4 > bytes.length) break;
        final nDims = data.getUint32(offset, Endian.little);
        offset += 4;
        offset += nDims * 8; // dimensions
        offset += 4; // ggml type
        offset += 8; // tensor data offset
        if (offset > bytes.length) break;
      }
    }

    final hasEmbeddedProjector = hasClipKey || hasVisionTensor;
    final isMultimodal = hasEmbeddedProjector || hasVisionKey || alwaysMultimodalArches.contains(arch);

    return GgufVisionInfo(architecture: arch, hasEmbeddedProjector: hasEmbeddedProjector, isMultimodal: isMultimodal);
  }

  static (int, String?) _skipValue(ByteData data, Uint8List bytes, int offset, int valType) {
    switch (valType) {
      case 0: // uint8
      case 1: // int8
      case 7: // bool
        return (offset + 1, null);
      case 2: // uint16
      case 3: // int16
        return (offset + 2, null);
      case 4: // uint32
      case 5: // int32
      case 6: // float32
        return (offset + 4, null);
      case 10: // uint64
      case 11: // int64
      case 12: // float64
        return (offset + 8, null);
      case 8: // string
        final len = data.getUint64(offset, Endian.little).toInt();
        offset += 8;
        final s = utf8.decode(bytes.sublist(offset, offset + len), allowMalformed: true);
        return (offset + len, s);
      case 9: // array
        final arrType = data.getUint32(offset, Endian.little);
        offset += 4;
        final arrLen = data.getUint64(offset, Endian.little).toInt();
        offset += 8;
        if (arrType == 8) {
          for (var j = 0; j < arrLen; j++) {
            final l = data.getUint64(offset, Endian.little).toInt();
            if (l < 0 || l > bytes.length - offset - 8) {
              throw const FormatException('GGUF string length out of range');
            }
            offset += 8 + l;
          }
        } else {
          int size = 0;
          if (arrType == 0 || arrType == 1 || arrType == 7) {
            size = 1;
          } else if (arrType == 2 || arrType == 3) {
            size = 2;
          } else if (arrType >= 4 && arrType <= 6) {
            size = 4;
          } else if (arrType >= 10 && arrType <= 12) {
            size = 8;
          }
          if (arrLen < 0 || (size > 0 && arrLen > (bytes.length - offset) ~/ size)) {
            throw const FormatException('GGUF list length out of range');
          }
          offset += arrLen * size;
        }
        return (offset, null);
      default:
        throw const FormatException('Unknown GGUF value type');
    }
  }
}
