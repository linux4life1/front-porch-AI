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

class StartupTrace {
  StartupTrace._();

  static final Stopwatch _sw = Stopwatch()..start();
  static final bool enabled = Platform.environment['FP_STARTUP_TRACE'] == '1';

  static void mark(String step) {
    if (!enabled) return;
    // ignore: avoid_print
    print('[startup] ${_sw.elapsedMilliseconds}ms  $step');
  }

  static Future<T> time<T>(String step, Future<T> Function() body) async {
    if (!enabled) return body();
    final start = _sw.elapsedMilliseconds;
    try {
      return await body();
    } finally {
      final end = _sw.elapsedMilliseconds;
      // ignore: avoid_print
      print('[startup] ${end}ms  $step (took ${end - start}ms)');
    }
  }
}
