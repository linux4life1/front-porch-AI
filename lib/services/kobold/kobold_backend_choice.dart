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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/gpu_backend_resolver.dart';
import 'package:front_porch_ai/utils/utils.dart';

import 'kobold_fit.dart';
import 'kobold_launch_config.dart';

class KoboldBackendChoice {
  const KoboldBackendChoice({required this.backend, this.gpuId, this.rocm = false, this.unified = false});

  final KoboldGpuBackend backend;

  final int? gpuId;

  final bool rocm;

  final bool unified;

  bool get onCard => unified || backend != KoboldGpuBackend.none;

  String get label => !onCard ? 'cpu' : memory.name;

  KoboldMemoryBackend get memory => unified
      ? KoboldMemoryBackend.metal
      : backend == KoboldGpuBackend.vulkan
      ? KoboldMemoryBackend.vulkan
      : rocm
      ? KoboldMemoryBackend.rocm
      : KoboldMemoryBackend.cuda;

  KoboldMachine machineFor(HardwareInfo hardware, FreeMemoryMb? free, {int cards = 1}) {
    final small = hardware.smallestCardMb;
    final others = (cards - 1) * (small - kKoboldDesktopReserveMb).clamp(0, small);
    final freeGraphics = free?.graphics;
    return KoboldMachine(
      backend: memory,
      totalGraphicsMb: onCard ? hardware.vramMb + (cards - 1) * small : 0,
      totalSystemMb: hardware.ramMb,
      freeGraphicsMb: onCard ? (freeGraphics == null ? null : freeGraphics + others) : 0,
      freeSystemMb: free?.system,
    );
  }

  int? fixedBatch({required bool automatic, required int chosen}) => !onCard
      ? kKoboldAutoBatches.first
      : automatic
      ? null
      : chosen;
}

KoboldBackendChoice koboldBackendFor({
  required HardwareInfo? hardware,
  bool? cublas,
  bool? vulkan,
  bool? rocm,
  bool? metal,
  int gpuId = 0,
  bool? unified,
  KoboldGpuBackend? preset,
  int? presetGpuId,
}) {
  final apple = unified ?? hardware?.hasMetal ?? Platform.isMacOS;
  if (preset != null) {
    return KoboldBackendChoice(backend: preset, gpuId: presetGpuId, rocm: rocm == true, unified: apple);
  }
  final resolved = GpuBackendResolver.resolve(
    userCublas: cublas,
    userVulkan: vulkan,
    userRocm: rocm,
    userMetal: metal,
    hasCuda: hardware?.hasCuda ?? false,
    vendor: hardware?.vendor ?? 'Unknown',
    onMac: apple,
  );
  return switch (resolved) {
    GpuBackend.cuda => KoboldBackendChoice(backend: KoboldGpuBackend.cuda, gpuId: gpuId, unified: apple),
    GpuBackend.rocm => KoboldBackendChoice(backend: KoboldGpuBackend.cuda, gpuId: gpuId, rocm: true, unified: apple),
    GpuBackend.vulkan => KoboldBackendChoice(backend: KoboldGpuBackend.vulkan, unified: apple),
    GpuBackend.metal || GpuBackend.cpu => KoboldBackendChoice(backend: KoboldGpuBackend.none, unified: apple),
  };
}
