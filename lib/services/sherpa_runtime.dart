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

import 'package:path/path.dart' as p;
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'windows_sherpa_onnx_runtime.dart';

const _sherpaCApiLib = {
  'macos': 'libsherpa-onnx-c-api.dylib',
  'linux': 'libsherpa-onnx-c-api.so',
  'windows': 'sherpa-onnx-c-api.dll',
};

String? sherpaNativeLibDir() {
  final env = Platform.environment['FP_SHERPA_LIB'];
  if (env != null && env.isNotEmpty) return env;
  final exeDir = File(Platform.resolvedExecutable).parent.path;
  final candidates = [
    if (Platform.isMacOS) p.join(File(exeDir).parent.path, 'Frameworks'),
    if (Platform.isLinux) p.join(exeDir, 'lib'),
    if (Platform.isWindows) exeDir,
  ];
  final name = _sherpaCApiLib[Platform.operatingSystem];
  for (final c in candidates) {
    if (name != null && File(p.join(c, name)).existsSync()) return c;
  }
  return null;
}

String? sherpaInitBindingsDir(String operatingSystem, String? foundDir) {
  if (operatingSystem == 'macos') return null;
  return foundDir;
}

void initSherpaBindings() {
  final found = sherpaNativeLibDir();
  if (Platform.isWindows) {
    ensureWindowsSherpaOnnxRuntime(found);
  }
  if (Platform.isMacOS && found != null) {
    final dylib = p.join(found, _sherpaCApiLib['macos']!);
    if (File(dylib).existsSync()) {
      DynamicLibrary.open(dylib);
    }
  }
  sherpa.initBindings(sherpaInitBindingsDir(Platform.operatingSystem, found));
}
