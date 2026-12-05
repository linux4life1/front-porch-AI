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

import 'dart:ffi';
import 'dart:io';

bool cpuHasAvx2() {
  try {
    if (Platform.isLinux) {
      final info = File('/proc/cpuinfo').readAsStringSync();
      return RegExp(r'\bavx2\b').hasMatch(info);
    }
    if (Platform.isWindows) {
      final isProcessorFeaturePresent = DynamicLibrary.open(
        'kernel32.dll',
      ).lookupFunction<Int32 Function(Uint32), int Function(int)>('IsProcessorFeaturePresent');
      const pfAvx2InstructionsAvailable = 40;
      return isProcessorFeaturePresent(pfAvx2InstructionsAvailable) != 0;
    }
  } catch (_) {
    /* no-op */
  }
  return true;
}
