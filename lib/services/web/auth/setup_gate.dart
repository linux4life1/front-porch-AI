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
import 'dart:math';

class SetupGate {
  SetupGate._();

  static bool isDirectLoopbackClient({required bool peerIsLoopback, String? xForwardedFor, String? xForwardedProto}) {
    if (!peerIsLoopback) return false;
    if (xForwardedFor != null && xForwardedFor.trim().isNotEmpty) {
      return false;
    }
    if (xForwardedProto != null && xForwardedProto.trim().isNotEmpty) {
      return false;
    }
    return true;
  }

  static String generateToken() {
    final bytes = List<int>.generate(18, (_) => Random.secure().nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  static bool tokensMatch(String? provided, String? expected) {
    if (provided == null || expected == null) return false;
    final a = provided.trim();
    final b = expected;
    if (a.isEmpty || b.isEmpty || a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
