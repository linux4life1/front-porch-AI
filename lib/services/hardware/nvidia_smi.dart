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

class NvidiaSmiResult {
  final String name;
  final int vramMb;

  final int cards;
  final int smallestMb;
  NvidiaSmiResult({required this.name, required this.vramMb, required this.cards, required this.smallestMb});
}

Future<ProcessResult?> runNvidiaSmi(List<String> args) async {
  try {
    final result = await Process.run('nvidia-smi', args);
    if (result.exitCode == 0) return result;
    debugPrint(
      '[Hardware] nvidia-smi on PATH returned exit code '
      '${result.exitCode}: ${result.stderr}',
    );
  } catch (e) {
    debugPrint('[Hardware] nvidia-smi not on PATH: $e');
  }

  if (Platform.isWindows) {
    const fallbackPaths = <String>[
      r'C:\Windows\System32\nvidia-smi.exe',
      r'C:\Program Files\NVIDIA Corporation\NVSMI\nvidia-smi.exe',
      r'C:\Program Files\NVIDIA Corporation\NVSMI\nvidia-smi',
    ];
    for (final path in fallbackPaths) {
      if (!await File(path).exists()) continue;
      try {
        final result = await Process.run(path, args);
        if (result.exitCode == 0) return result;
        debugPrint(
          '[Hardware] $path returned exit code ${result.exitCode}: '
          '${result.stderr}',
        );
      } catch (e) {
        debugPrint('[Hardware] failed to run $path: $e');
      }
    }
  }
  return null;
}

NvidiaSmiResult parseNvidiaSmi(String stdout) {
  final lines = stdout.trim().split('\n');
  String bestName = 'Unknown GPU';
  int bestVram = 0;
  var cards = 0;
  var smallest = 0;
  for (final line in lines) {
    if (line.trim().isEmpty) continue;
    final commaIdx = line.indexOf(',');
    if (commaIdx < 0) continue;
    final namePart = line.substring(0, commaIdx).trim();
    final vramPart = line.substring(commaIdx + 1).trim();
    if (namePart.isEmpty) continue;
    cards++;

    final vramDigits = RegExp(r'^(\d+)').firstMatch(vramPart);
    final smiVram = vramDigits == null ? 0 : int.tryParse(vramDigits.group(1)!) ?? 0;

    if (smiVram > 0 && (smallest == 0 || smiVram < smallest)) {
      smallest = smiVram;
    }
    if (smiVram > bestVram) {
      bestVram = smiVram;
      bestName = namePart;
    } else if (bestName == 'Unknown GPU' && namePart.isNotEmpty) {
      bestName = namePart;
      if (smiVram > 0) bestVram = smiVram;
    }
  }
  return NvidiaSmiResult(
    name: bestName,
    vramMb: bestVram,
    cards: cards,
    smallestMb: smallest == 0 ? bestVram : smallest,
  );
}
