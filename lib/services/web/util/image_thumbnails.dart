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

import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:shelf/shelf.dart' as shelf;

class ThumbnailCache {
  ThumbnailCache(this._cacheDir);

  final Directory _cacheDir;

  static const int _minWidth = 32;
  static const int _maxWidth = 1024;

  Future<void> _generationGate = Future.value();

  Future<shelf.Response> serve(shelf.Request request, File? file, {String cacheControl = 'public, max-age=3600'}) async {
    if (file == null || !await file.exists()) {
      return shelf.Response.notFound('No avatar');
    }

    try {
      return await _serveExisting(request, file, cacheControl);
    } on PathNotFoundException catch (error) {
      // Deletion may win while this request waits for the thumbnail queue.
      // Only a missing source image is an expected avatar fallback.
      if (error.path != file.path) rethrow;
      return shelf.Response.notFound('No avatar');
    }
  }

  Future<shelf.Response> _serveExisting(shelf.Request request, File file, String cacheControl) async {
    final int sourceMtime = (await file.stat()).modified.millisecondsSinceEpoch;
    final int? width = _parseWidth(request.url.queryParameters['w']);

    final List<int> body;
    final String contentType;
    final String etagBody;
    if (width == null) {
      body = await file.readAsBytes();
      contentType = 'image/png';
      etagBody = '$sourceMtime-full';
    } else {
      final thumb = await bytesFor(file, width, sourceMtime);
      body = thumb.bytes;
      contentType = thumb.contentType;
      etagBody = '$sourceMtime-$width-${contentType == 'image/jpeg' ? 'j' : 'p'}';
      cacheControl = request.url.queryParameters.containsKey('v') ? 'public, max-age=604800, immutable' : 'public, max-age=604800';
    }

    final etag = '"$etagBody"';
    if (request.headers['if-none-match'] == etag) {
      return shelf.Response(304, headers: {'ETag': etag, 'Cache-Control': cacheControl});
    }

    return shelf.Response.ok(body, headers: {'Content-Type': contentType, 'Cache-Control': cacheControl, 'ETag': etag});
  }

  Future<ThumbnailBytes> bytesFor(File source, int width, [int? sourceMtime]) async {
    final int mtime = sourceMtime ?? (await source.stat()).modified.millisecondsSinceEpoch;
    final String key = '${_hash(source.path)}_$width';
    final File jpg = File('${_cacheDir.path}${Platform.pathSeparator}$key.jpg');
    final File png = File('${_cacheDir.path}${Platform.pathSeparator}$key.png');

    for (final cached in [jpg, png]) {
      if (await cached.exists() && (await cached.stat()).modified.millisecondsSinceEpoch >= mtime) {
        return ThumbnailBytes(await cached.readAsBytes(), cached == jpg ? 'image/jpeg' : 'image/png');
      }
    }

    final Future<void> queuedBehind = _generationGate;
    final Completer<void> mine = Completer<void>();
    _generationGate = mine.future;
    await queuedBehind;
    Uint8List raw = Uint8List(0);
    ThumbnailBytes? generated;
    try {
      raw = await source.readAsBytes();
      generated = await Isolate.run(() {
        final decoded = img.decodeImage(raw);
        if (decoded == null) return null;
        final resized = decoded.width > width ? img.copyResize(decoded, width: width, interpolation: img.Interpolation.average) : decoded;
        return _hasRealTransparency(resized)
            ? ThumbnailBytes(img.encodePng(resized), 'image/png')
            : ThumbnailBytes(img.encodeJpg(resized, quality: 82), 'image/jpeg');
      });
    } finally {
      mine.complete();
    }
    if (generated == null) {
      return ThumbnailBytes(raw, 'image/png');
    }

    final bool transparent = generated.contentType == 'image/png';
    await _persist(transparent ? png : jpg, generated.bytes, sibling: transparent ? jpg : png);
    return generated;
  }

  Future<void> _persist(File out, List<int> bytes, {required File sibling}) async {
    try {
      if (!await _cacheDir.exists()) await _cacheDir.create(recursive: true);
      final tmp = File('${out.path}.${DateTime.now().microsecondsSinceEpoch}.part');
      await tmp.writeAsBytes(bytes, flush: true);
      await tmp.rename(out.path);
      if (await sibling.exists()) await sibling.delete();
    } catch (_) {
      /* no-op */
    }
  }

  int? _parseWidth(String? raw) {
    if (raw == null) return null;
    final v = int.tryParse(raw);
    if (v == null) return null;
    return v.clamp(_minWidth, _maxWidth);
  }

  static bool _hasRealTransparency(img.Image image) {
    if (!image.hasAlpha) return false;
    for (final p in image) {
      if (p.a < p.maxChannelValue) return true;
    }
    return false;
  }

  static String _hash(String s) {
    var hash = 0xcbf29ce484222325;
    for (final c in s.codeUnits) {
      hash = (hash ^ c) * 0x100000001b3;
    }
    return hash.toUnsigned(64).toRadixString(16);
  }
}

class ThumbnailBytes {
  ThumbnailBytes(this.bytes, this.contentType);

  final Uint8List bytes;
  final String contentType;
}
