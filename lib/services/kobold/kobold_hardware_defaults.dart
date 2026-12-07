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
import 'package:front_porch_ai/services/cpu_topology.dart';

import 'kobold_launch_config.dart';

Future<int?> detectPhysicalCpuCores() async => cpuTopology().physical;

Future<int> suggestKoboldThreads() async => workerThreadsFor(topology: cpuTopology());

({KoboldGpuBackend backend, int? gpuId}) koboldGpuFor(HardwareInfo? hw, {required int gpuId}) {
  if (hw == null) return (backend: KoboldGpuBackend.none, gpuId: null);
  if (hw.hasCuda) return (backend: KoboldGpuBackend.cuda, gpuId: gpuId);
  if (hw.hasMetal) return (backend: KoboldGpuBackend.none, gpuId: null);
  if (hw.vendor == 'AMD' || hw.vendor == 'Intel') {
    return (backend: KoboldGpuBackend.vulkan, gpuId: null);
  }
  if (Platform.isWindows) return (backend: KoboldGpuBackend.vulkan, gpuId: 0);
  return (backend: KoboldGpuBackend.none, gpuId: null);
}
