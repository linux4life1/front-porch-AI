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
import 'dart:typed_data';

import 'package:shelf/shelf.dart' as shelf;

class RequestBody {
  const RequestBody._();

  static const int defaultMaxBytes = 8 * 1024 * 1024;

  static const int uploadMaxBytes = 32 * 1024 * 1024;

  static const int packageMaxBytes = 256 * 1024 * 1024;

  static Future<Uint8List> readBytes(shelf.Request request, {int maxBytes = defaultMaxBytes}) async {
    final declared = request.contentLength;
    if (declared != null && declared > maxBytes) {
      throw const BodyTooLarge();
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in request.read()) {
      builder.add(chunk);
      if (builder.length > maxBytes) throw const BodyTooLarge();
    }
    return builder.takeBytes();
  }

  static Future<String> readString(shelf.Request request, {int maxBytes = defaultMaxBytes}) async {
    return utf8.decode(await readBytes(request, maxBytes: maxBytes), allowMalformed: true);
  }

  static Future<Map<String, dynamic>> readJsonMap(shelf.Request request, {int maxBytes = defaultMaxBytes}) async {
    final raw = await readString(request, maxBytes: maxBytes);
    if (raw.trim().isEmpty) return <String, dynamic>{};
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Expected a JSON object body');
    }
    return decoded;
  }
}

class BodyTooLarge implements Exception {
  const BodyTooLarge();
  @override
  String toString() => 'Request body too large';
}
