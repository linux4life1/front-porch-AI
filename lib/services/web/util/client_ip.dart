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

import 'dart:io' show HttpConnectionInfo, InternetAddress;

import 'package:shelf/shelf.dart' as shelf;

bool requestPeerIsLoopback(shelf.Request request) {
  final conn = request.context['shelf.io.connection_info'];
  return conn is HttpConnectionInfo && conn.remoteAddress.isLoopback;
}

String? requestClientIp(shelf.Request request) {
  if (requestPeerIsLoopback(request)) {
    final forwarded = request.headers['x-forwarded-for'];
    if (forwarded != null && forwarded.isNotEmpty) {
      return _rightmostParsedNonLoopbackHop(forwarded);
    }
  }
  final conn = request.context['shelf.io.connection_info'];
  if (conn is HttpConnectionInfo) return conn.remoteAddress.address;
  return null;
}

String? _rightmostParsedNonLoopbackHop(String forwarded) {
  final hops = forwarded.split(',');
  for (var i = hops.length - 1; i >= 0; i--) {
    final hop = hops[i].trim();
    if (hop.isEmpty) continue;
    final parsed = InternetAddress.tryParse(hop);
    if (parsed == null || parsed.isLoopback) continue;
    return hop;
  }
  return null;
}
