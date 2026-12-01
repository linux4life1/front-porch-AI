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

/// Physical CPU cores, asked of the operating system; null when no probe
/// answered.
///
/// This used to answer with `Platform.numberOfProcessors` — the *thread*
/// count — whenever its probe failed, and the answer came back as a plain
/// `int`, so no caller could tell a measurement from a guess. On Windows the
/// only probe was `wmic`, which Microsoft removed from Windows 11 24H2 and
/// 25H2 in the August 2026 preview update: every patched Windows box fell
/// through to the thread count, read as cores, and an 8-core/16-thread
/// machine was offered 15 threads. See [cpuTopology] for where the numbers
/// now come from.
Future<int?> detectPhysicalCpuCores() async => cpuTopology().physical;

/// Threads to give KoboldCpp. Apple Silicon: its performance cores (the
/// efficiency cores slow the maths and the app's window needs some of them;
/// a preset that asked for every core but one on an 18-core Mac starved the
/// window while a long prompt was read). A machine with hyper-threading:
/// the physical cores, whose second threads keep the app responsive. A
/// machine whose cores are unknown: half its threads, because under-asking
/// costs a little speed and over-asking starves the window.
Future<int> suggestKoboldThreads() async =>
    workerThreadsFor(topology: cpuTopology());

/// The graphics backend a brand-new preset should name for this machine.
///
/// A default to start the editor from, not what a launch runs and not what
/// the Local model card judges: those honour the user's own switches (see
/// [koboldBackendFor]). A preset is a file, so this one never names ROCm.
///
/// [gpuId] is the card the user chose in Settings; it is used for CUDA so a
/// laptop with an integrated chip and a discrete card lands on the right one.
({KoboldGpuBackend backend, int? gpuId}) koboldGpuFor(
  HardwareInfo? hw, {
  required int gpuId,
}) {
  if (hw == null) return (backend: KoboldGpuBackend.none, gpuId: null);
  if (hw.hasCuda) return (backend: KoboldGpuBackend.cuda, gpuId: gpuId);
  // Metal is automatic on Apple hardware; no setting is needed.
  if (hw.hasMetal) return (backend: KoboldGpuBackend.none, gpuId: null);
  // Vulkan, never hipblas: a preset must also run on mainline KoboldCpp
  // builds, which on Windows have no hipblas at all.
  if (hw.vendor == 'AMD' || hw.vendor == 'Intel') {
    return (backend: KoboldGpuBackend.vulkan, gpuId: null);
  }
  if (Platform.isWindows) return (backend: KoboldGpuBackend.vulkan, gpuId: 0);
  return (backend: KoboldGpuBackend.none, gpuId: null);
}
