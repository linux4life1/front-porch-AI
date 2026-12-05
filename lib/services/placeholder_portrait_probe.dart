// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

const int kPlaceholderPortraitWidth = 400;
const int kPlaceholderPortraitHeight = 600;

bool isSolidPlaceholderImage(img.Image decoded) {
  if (decoded.width != kPlaceholderPortraitWidth || decoded.height != kPlaceholderPortraitHeight) {
    return false;
  }
  int? r0, g0, b0;
  for (final yf in const [0.0, 0.25, 0.5, 0.75, 1.0]) {
    for (final xf in const [0.0, 0.25, 0.5, 0.75, 1.0]) {
      final px = decoded.getPixel((xf * (decoded.width - 1)).round(), (yf * (decoded.height - 1)).round());
      final r = px.r.toInt(), g = px.g.toInt(), b = px.b.toInt();
      if (r0 == null) {
        r0 = r;
        g0 = g;
        b0 = b;
      } else if (r != r0 || g != g0 || b != b0) {
        return false;
      }
    }
  }
  return true;
}

class PlaceholderPortraitProbe {
  PlaceholderPortraitProbe._();

  static final Map<String, Future<bool>> _pending = {};
  static final Map<String, bool> _known = {};

  static String _key(String path, Object version) => '$path|$version';

  static bool? known(File file, {required Object version}) => _known[_key(file.path, version)];

  static Future<bool> check(File file, {required Object version}) {
    final key = _key(file.path, version);
    final done = _known[key];
    if (done != null) return SynchronousFuture(done);
    return _pending[key] ??= _probe(file).then((answer) {
      _pending.remove(key);
      _known[key] = answer;
      return answer;
    });
  }

  static Future<bool> _probe(File file) async {
    try {
      if (!await file.exists()) return false;
      if (!await mightBeFlatPlaceholder(file)) return false;
      final bytes = await file.readAsBytes();
      return await Isolate.run(() {
        final decoded = img.decodeImage(bytes);
        return decoded != null && isSolidPlaceholderImage(decoded);
      });
    } catch (e) {
      debugPrint('PlaceholderPortraitProbe: ${file.path}: $e');
      return false;
    }
  }

  @visibleForTesting
  static Future<bool> mightBeFlatPlaceholder(File file) async {
    final raf = await file.open();
    try {
      final head = await raf.read(24);
      if (head.length < 24) return false;
      const sig = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
      for (var i = 0; i < sig.length; i++) {
        if (head[i] != sig[i]) return false;
      }
      if (_u32(head, 16) != kPlaceholderPortraitWidth || _u32(head, 20) != kPlaceholderPortraitHeight) {
        return false;
      }
      var at = 8;
      var imageBytes = 0;
      final fileLength = await raf.length();
      while (at + 8 <= fileLength) {
        await raf.setPosition(at);
        final chunk = await raf.read(8);
        if (chunk.length < 8) break;
        final length = _u32(chunk, 0);
        final type = String.fromCharCodes(chunk.sublist(4, 8));
        if (type == 'IDAT') {
          imageBytes += length;
          if (imageBytes > _kFlatImageDataMaxBytes) return false;
        } else if (type == 'IEND') {
          break;
        }
        at += 12 + length;
      }
      return imageBytes > 0;
    } finally {
      await raf.close();
    }
  }

  static const int _kFlatImageDataMaxBytes = 16 * 1024;

  static int _u32(List<int> b, int at) => (b[at] << 24) | (b[at + 1] << 16) | (b[at + 2] << 8) | b[at + 3];

  @visibleForTesting
  static void clearCache() {
    _pending.clear();
    _known.clear();
  }
}
