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

import 'package:archive/archive.dart' show getCrc32;
import 'package:image/image.dart' as img;

class PngMetadataUtils {
  static String? extractTextChunk(List<int> bytes, String keyword) {
    if (bytes.length < 8) return null;

    const signature = [137, 80, 78, 71, 13, 10, 26, 10];
    for (int i = 0; i < 8; i++) {
      if (bytes[i] != signature[i]) return null;
    }

    int offset = 8;

    while (offset + 12 <= bytes.length) {
      final length = (bytes[offset] << 24) | (bytes[offset + 1] << 16) | (bytes[offset + 2] << 8) | bytes[offset + 3];
      offset += 4;

      final type = String.fromCharCodes(bytes.sublist(offset, offset + 4));
      offset += 4;

      final dataStart = offset;
      final dataEnd = offset + length;

      if (dataEnd + 4 > bytes.length) break;

      if (type == 'tEXt' || type == 'iTXt') {
        final text = _parseTextChunk(bytes.sublist(dataStart, dataEnd), type, keyword);
        if (text != null) return text;
      }

      offset = dataEnd + 4;

      if (type == 'IEND') break;
    }

    return null;
  }

  static String? _parseTextChunk(List<int> data, String type, String keyword) {
    final nullIndex = data.indexOf(0);
    if (nullIndex == -1) return null;
    final chunkKeyword = String.fromCharCodes(data.sublist(0, nullIndex));
    if (chunkKeyword != keyword) return null;

    if (type == 'tEXt') {
      return String.fromCharCodes(data.sublist(nullIndex + 1));
    }

    int pos = nullIndex + 1;
    if (pos + 2 > data.length) return null;
    pos += 2; // skip flags
    while (pos < data.length && data[pos] != 0) {
      pos++;
    }
    pos++; // skip language null
    while (pos < data.length && data[pos] != 0) {
      pos++;
    }
    pos++; // skip translated keyword null
    if (pos >= data.length) return null;
    return utf8.decode(data.sublist(pos));
  }

  static Future<String?> extractTextChunkFromFile(String path, String keyword) async {
    RandomAccessFile? handle;
    try {
      handle = await File(path).open();
      final signature = await handle.read(8);
      if (signature.length < 8) return null;
      const expected = [137, 80, 78, 71, 13, 10, 26, 10];
      for (var i = 0; i < 8; i++) {
        if (signature[i] != expected[i]) return null;
      }

      final length = await handle.length();
      var offset = 8;
      while (offset + 12 <= length) {
        final header = await handle.read(8);
        if (header.length < 8) return null;
        final dataLength = (header[0] << 24) | (header[1] << 16) | (header[2] << 8) | header[3];
        final type = String.fromCharCodes(header.sublist(4, 8));
        final dataStart = offset + 8;
        if (dataStart + dataLength + 4 > length) return null;

        if (type == 'tEXt' || type == 'iTXt') {
          final data = await handle.read(dataLength);
          if (data.length < dataLength) return null;
          final text = _parseTextChunk(data, type, keyword);
          if (text != null) return text;
        } else if (type == 'IEND') {
          return null;
        }

        offset = dataStart + dataLength + 4;
        await handle.setPosition(offset);
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      await handle?.close();
    }
  }

  static List<int> encodeWithTextChunk(img.Image image, String keyword, String text) {
    image.textData ??= {};
    image.textData![keyword] = text;
    return img.encodePng(image);
  }

  static Uint8List? replaceTextChunk(List<int> bytes, String keyword, String text, {bool insertIfMissing = false}) {
    const signature = [137, 80, 78, 71, 13, 10, 26, 10];
    if (bytes.length < 8) return null;
    for (var i = 0; i < 8; i++) {
      if (bytes[i] != signature[i]) return null;
    }
    var offset = 8;
    while (offset + 12 <= bytes.length) {
      final length = (bytes[offset] << 24) | (bytes[offset + 1] << 16) | (bytes[offset + 2] << 8) | bytes[offset + 3];
      final type = String.fromCharCodes(bytes.sublist(offset + 4, offset + 8));
      final dataStart = offset + 8;
      final next = dataStart + length + 4;
      if (next > bytes.length) return null;
      if (type == 'tEXt' || type == 'iTXt') {
        final data = bytes.sublist(dataStart, dataStart + length);
        final previous = _parseTextChunk(data, type, keyword);
        if (previous != null) {
          if (type == 'iTXt') {
            // Preserve the language tag and translated keyword. Never write
            // uncompressed text into a chunk marked as compressed.
            final flag = data.indexOf(0) + 1;
            if (data[flag] != 0 || data[flag + 1] != 0) return null;
            final prefix = data.sublist(0, data.length - utf8.encode(previous).length);
            return _putText(bytes, keyword, text, offset, next, internationalPrefix: prefix);
          }
          return _putText(bytes, keyword, text, offset, next);
        }
      }
      if (type == 'IEND') return insertIfMissing ? _putText(bytes, keyword, text, offset, offset) : null;
      offset = next;
    }
    return null;
  }

  static Uint8List _putText(List<int> bytes, String keyword, String text, int offset, int next, {List<int>? internationalPrefix}) {
    final body = internationalPrefix == null ? [...latin1.encode(keyword), 0, ...latin1.encode(text)] : [...internationalPrefix, ...utf8.encode(text)];
    final typed = [...ascii.encode(internationalPrefix == null ? 'tEXt' : 'iTXt'), ...body];
    final crc = getCrc32(typed);
    return (BytesBuilder(copy: false)
          ..add(bytes.sublist(0, offset))
          ..add(_u32(body.length))
          ..add(typed)
          ..add(_u32(crc))
          ..add(bytes.sublist(next)))
        .takeBytes();
  }

  static List<int> _u32(int v) => [(v >> 24) & 0xff, (v >> 16) & 0xff, (v >> 8) & 0xff, v & 0xff];
}
