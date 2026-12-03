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
import 'package:front_porch_ai/services/hardware_service.dart';
import 'package:front_porch_ai/utils/utils.dart';

import 'nvidia_smi.dart';

extension HardwareServiceFreeMemory on HardwareService {
  Future<FreeMemoryMb> readFreeMemory({int? gpuId}) async {
    int? system;
    try {
      system = await _freeSystemMb();
    } catch (e) {
      debugPrint('[Hardware] free system memory unknown: $e');
    }
    int? graphics;
    try {
      graphics = await _freeGraphicsMb(hardwareInfo, gpuId, system);
    } catch (e) {
      debugPrint('[Hardware] free graphics memory unknown: $e');
    }
    return (graphics: graphics, system: system);
  }
}

Future<int?> _freeSystemMb() async {
  if (Platform.isLinux) {
    return meminfoAvailableMb(await File('/proc/meminfo').readAsString());
  }
  if (Platform.isMacOS) {
    final r = await Process.run('vm_stat', const []);
    return r.exitCode == 0 ? vmStatAvailableMb('${r.stdout}') : null;
  }
  if (Platform.isWindows) {
    final r = await Process.run('powershell', const [
      '-NoProfile',
      '-Command',
      '(Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory',
    ]);
    return r.exitCode == 0 ? windowsFreeMb('${r.stdout}') : null;
  }
  return null;
}

Future<int?> _freeGraphicsMb(HardwareInfo? info, int? gpuId, int? freeSystem) async {
  if (info == null) return null;
  if (Platform.isMacOS) {
    if (info.vramMb <= 0) return null;
    return freeSystem == null ? info.vramMb : (freeSystem < info.vramMb ? freeSystem : info.vramMb);
  }
  if (info.hasCuda || info.vendor == 'NVIDIA') {
    final r = await runNvidiaSmi(const ['--query-gpu=memory.free', '--format=csv,noheader,nounits']);
    if (r != null) return nvidiaFreeMb('${r.stdout}', gpuId: gpuId);
  }
  if (Platform.isLinux && info.vendor == 'AMD') {
    final cards = await amdDrmCards();
    if (cards.isEmpty) return null;
    return amdChosenFreeMb([
      for (final c in cards)
        if (c.used != null) amdFreeMb(totalBytes: c.total, usedBytes: c.used!),
    ], gpuId: gpuId);
  }
  return null;
}

Future<List<({int id, String total, String? used})>> amdDrmCards([String root = '/sys/class/drm']) async {
  final drm = Directory(root);
  if (!await drm.exists()) return const [];
  final cards = <({int id, String total, String? used})>[];
  await for (final entry in drm.list()) {
    final n = RegExp(r'^card(\d+)$').firstMatch(entry.uri.pathSegments.where((s) => s.isNotEmpty).last);
    final total = File('${entry.path}/device/mem_info_vram_total');
    if (n == null || !await total.exists()) continue;
    final used = File('${entry.path}/device/mem_info_vram_used');
    cards.add((
      id: int.parse(n.group(1)!),
      total: (await total.readAsString()).trim(),
      used: await used.exists() ? (await used.readAsString()).trim() : null,
    ));
  }
  cards.sort((a, b) => a.id.compareTo(b.id));
  return cards;
}
