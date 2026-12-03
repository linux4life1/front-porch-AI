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

import 'dart:io';

import 'package:shelf/shelf.dart' as shelf;

class GzipMiddleware {
  const GzipMiddleware({this.minBytes = 1024});

  final int minBytes;

  shelf.Middleware get middleware => (shelf.Handler inner) {
    return (shelf.Request request) async {
      final response = await inner(request);

      if (request.headers[HttpHeaders.upgradeHeader] != null) return response;

      final accept = request.headers[HttpHeaders.acceptEncodingHeader] ?? '';
      if (!accept.contains('gzip')) return response;
      if (response.headers.containsKey(HttpHeaders.contentEncodingHeader)) {
        return response;
      }
      final length = response.contentLength;
      if (length == null || length < minBytes) return response;
      if (!_isCompressible(response.mimeType)) return response;

      final chunks = await response.read().toList();
      final raw = chunks.expand((c) => c).toList();
      final compressed = gzip.encode(raw);

      return response.change(
        headers: {
          HttpHeaders.contentEncodingHeader: 'gzip',
          HttpHeaders.contentLengthHeader: '${compressed.length}',
          'Vary': _vary(response.headers['vary']),
        },
        body: compressed,
      );
    };
  };

  static bool _isCompressible(String? mime) {
    if (mime == null) return false;
    return mime == 'application/json' ||
        mime == 'application/x-ndjson' ||
        mime.startsWith('text/') ||
        mime == 'application/javascript' ||
        mime == 'application/manifest+json' ||
        mime == 'image/svg+xml';
  }

  static String _vary(String? existing) {
    if (existing == null || existing.isEmpty) return 'Accept-Encoding';
    if (existing.toLowerCase().contains('accept-encoding')) return existing;
    return '$existing, Accept-Encoding';
  }
}
