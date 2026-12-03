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

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;

import 'kcpps_codec.dart';
import 'kcpps_old_names.dart';
import 'kcpps_risky_keys.dart';

class KoboldPresetProblem implements Exception {
  const KoboldPresetProblem(this.message);
  final String message;
  @override
  String toString() => message;
}

Future<KcppsOk> readKoboldPreset(String kcppsPath) async {
  final name = path.basename(kcppsPath);
  final String text;
  try {
    text = await File(kcppsPath).readAsString();
  } on Object catch (e) {
    debugPrint('[Kobold] could not open the preset $kcppsPath: $e');
    throw KoboldPresetProblem(
      'The preset "$name" could not be opened. Pick another preset, or '
      'none, in Settings.',
    );
  }
  final read = readKcpps(text);
  if (read is! KcppsOk) {
    throw KoboldPresetProblem(
      'The preset "$name" can\'t be read. ${(read as KcppsBroken).reason} '
      'Pick another preset, or none, in Settings.',
    );
  }
  return read;
}

String? kcppsPresetProblem(Map<String, dynamic> preset) =>
    kcppsRiskyPresetProblem(preset) ?? kcppsOldNamesProblem(preset);

Future<String?> koboldPresetProblem(String? kcppsPath) async {
  if (kcppsPath == null || kcppsPath.isEmpty) return null;
  try {
    return kcppsPresetProblem((await readKoboldPreset(kcppsPath)).raw);
  } on KoboldPresetProblem catch (e) {
    return e.message;
  } on Object catch (e) {
    debugPrint('[Kobold] could not check the preset $kcppsPath: $e');
    return 'The preset "${path.basename(kcppsPath)}" can\'t be read. Pick '
        'another preset, or none, in Settings.';
  }
}
