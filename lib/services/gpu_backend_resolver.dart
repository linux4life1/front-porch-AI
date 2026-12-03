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

import 'package:front_porch_ai/utils/utils.dart';

enum GpuBackend { cuda, rocm, vulkan, metal, cpu }

class GpuBackendResolver {
  static GpuBackend resolve({
    required bool? userCublas,
    required bool? userVulkan,
    required bool? userRocm,
    required bool? userMetal,
    required bool hasCuda,
    required String vendor,
    bool? onMac,
  }) {
    if (userRocm == true) return GpuBackend.rocm;
    if (userCublas == true) return GpuBackend.cuda;
    if (userVulkan == true) return GpuBackend.vulkan;
    if (userMetal == true) return GpuBackend.metal;
    if (userRocm == false && userCublas == false && userVulkan == false && userMetal == false) {
      return GpuBackend.cpu;
    }
    return _auto(hasCuda: hasCuda, vendor: vendor, onMac: onMac ?? Platform.isMacOS);
  }

  static bool isAutomatic({
    required bool? userCublas,
    required bool? userVulkan,
    required bool? userRocm,
    required bool? userMetal,
  }) => userCublas == null && userVulkan == null && userRocm == null && userMetal == null;

  static GpuBackend _auto({required bool hasCuda, required String vendor, required bool onMac}) {
    if (onMac) return GpuBackend.metal;
    if (hasCuda) return GpuBackend.cuda;
    if (vendor == 'AMD' || vendor == 'Intel') return GpuBackend.vulkan;
    return GpuBackend.cpu;
  }

  static String describe(GpuBackend backend, String vendor) {
    switch (backend) {
      case GpuBackend.cuda:
        return 'CUDA (NVIDIA GPU detected)';
      case GpuBackend.vulkan:
        return 'Vulkan ($vendor GPU detected)';
      case GpuBackend.metal:
        return 'Metal (Apple Silicon)';
      case GpuBackend.rocm:
        return 'ROCm (expert override)';
      case GpuBackend.cpu:
        return 'CPU only';
    }
  }

  static String? hsaOverrideForGfx(String gfx) {
    final name = gfx.trim().toLowerCase();
    if (!name.startsWith('gfx')) return null;
    const supported = {
      'gfx900', 'gfx906', 'gfx908', 'gfx90a', 'gfx942',
      'gfx1030', 'gfx1100', 'gfx1201', //
    };
    if (supported.contains(name)) return null;
    if (RegExp(r'^gfx103[0-9]$').hasMatch(name)) return '10.3.0';
    if (RegExp(r'^gfx11[0-9][0-9]$').hasMatch(name)) return '11.0.0';
    if (RegExp(r'^gfx120[0-9]$').hasMatch(name)) return '12.0.1';
    return null; // unknown arch — don't guess, let ROCm report honestly
  }

  static String? gfxFromRocminfo(String output) {
    final matches = RegExp(r'Name:\s+(gfx[0-9a-f]+)').allMatches(output).map((m) => m.group(1)!).toSet().toList();
    if (matches.isEmpty) return null;
    matches.sort();
    return matches.last;
  }

  static Future<String?> gfxFromKfdTopology([String nodesRoot = '/sys/class/kfd/kfd/topology/nodes']) async {
    final nodes = Directory(nodesRoot);
    if (!await nodes.exists()) return null;
    final found = <String>{};
    await for (final node in nodes.list()) {
      final props = File('${node.path}/properties');
      if (!await props.exists()) continue;
      final v = kfdGfxTargetVersion(await props.readAsString());
      final gfx = v == null ? null : gfxFromKfdTargetVersion(v);
      if (gfx != null) found.add(gfx);
    }
    if (found.isEmpty) return null;
    return (found.toList()..sort()).last;
  }

  static Future<String?> _detectGfx() async {
    try {
      final res = await Process.run('rocminfo', []);
      if (res.exitCode == 0) {
        final gfx = gfxFromRocminfo(res.stdout.toString());
        if (gfx != null) return gfx;
      }
    } on ProcessException { /* no-op */ }
    return gfxFromKfdTopology();
  }

  static Future<Map<String, String>> rocmEnvironment() async {
    if (!Platform.isLinux) return const {};
    if (Platform.environment.containsKey('HSA_OVERRIDE_GFX_VERSION')) {
      return const {};
    }
    try {
      final gfx = await _detectGfx();
      if (gfx == null) return const {};
      final override = hsaOverrideForGfx(gfx);
      if (override == null) return const {};
      // ignore: avoid_print
      print('[ROCm] $gfx needs HSA_OVERRIDE_GFX_VERSION=$override — set');
      return {'HSA_OVERRIDE_GFX_VERSION': override};
    } catch (e) {
      // ignore: avoid_print
      print('[ROCm] gfx arch not read, launching without an override: $e');
      return const {};
    }
  }
}
