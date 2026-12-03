// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/services/gpu_backend_resolver.dart';

const kLinuxOldPcEngine = 'koboldcpp-linux-x64-oldpc';

const Map<String, Set<GpuBackend>> kLinuxEngineBuilds = {
  'koboldcpp-linux-x64': {GpuBackend.cuda, GpuBackend.vulkan, GpuBackend.cpu},
  'koboldcpp-linux-x64-rocm': {GpuBackend.rocm, GpuBackend.vulkan, GpuBackend.cpu},
  'koboldcpp-linux-x64-nocuda': {GpuBackend.vulkan, GpuBackend.cpu},
  kLinuxOldPcEngine: {GpuBackend.cuda, GpuBackend.vulkan, GpuBackend.cpu},
};

String? linuxEngineFor({
  required String wanted,
  required GpuBackend backend,
  required Iterable<String> onDisk,
  required bool avx2,
}) {
  final present = onDisk.toSet();
  if (present.contains(wanted)) return wanted;
  for (final MapEntry(key: name, value: runs) in kLinuxEngineBuilds.entries) {
    if (!present.contains(name)) continue;
    if (!avx2 && name != kLinuxOldPcEngine) continue;
    if (runs.contains(backend)) return name;
  }
  return null;
}
