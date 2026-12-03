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

import 'kobold_launch_config.dart';

class KoboldAppSettings {
  const KoboldAppSettings({
    required this.contextSize,
    required this.batchSize,
    required this.layersManual,
    required this.manualLayers,
    required this.backend,
    required this.gpuId,
    required this.rocm,
    required this.flashAttention,
    required this.kvQuant,
    required this.mlock,
    this.rocmFlashAttentionFailed = false,
    this.flashAttentionRiskAccepted = false,
  });

  final int contextSize;
  final int batchSize;

  final bool layersManual;
  final int manualLayers;
  final KoboldGpuBackend backend;
  final int? gpuId;

  final bool rocm;
  final bool flashAttention;
  final KvQuant kvQuant;
  final bool mlock;

  final bool rocmFlashAttentionFailed;

  final bool flashAttentionRiskAccepted;
}

class KoboldModelFacts {
  const KoboldModelFacts({this.isMoe = false, this.expertsShareGpuMemory = false, this.architecture});

  final bool isMoe;

  final String? architecture;

  final bool expertsShareGpuMemory;
}

const String kKoboldFlashAttentionCrashWarning = 'Gemma 4 on Vulkan: in testing this has caused KoboldCpp to crash.';

bool koboldFlashAttentionRisky({required KoboldGpuBackend backend, String? architecture}) =>
    backend == KoboldGpuBackend.vulkan && architecture == 'gemma4';

bool koboldFlashAttentionRuns({
  required KoboldGpuBackend backend,
  required bool rocm,
  String? architecture,
  bool rocmFailedBefore = false,
  bool riskAccepted = false,
}) =>
    !(koboldFlashAttentionRisky(backend: backend, architecture: architecture) && !riskAccepted) &&
    !(rocm && rocmFailedBefore);

String? koboldFlashAttentionNote({
  required KoboldGpuBackend backend,
  required bool rocm,
  String? architecture,
  bool rocmFailedBefore = false,
  bool riskAccepted = false,
}) {
  if (rocm && rocmFailedBefore) {
    return 'Flash attention is off: KoboldCpp stopped on this machine with it '
        'on. Cache compression needs it, so the cache is full size.';
  }
  if (!riskAccepted && koboldFlashAttentionRisky(backend: backend, architecture: architecture)) {
    return 'Flash attention is off for Gemma 4 on Vulkan: in testing it has '
        'caused KoboldCpp to crash. It can be turned on in Advanced Launch '
        'Options. Cache compression needs it, so the cache is full size.';
  }
  return null;
}

({bool flashAttention, KvQuant kvQuant}) koboldFlashAndCache({
  required bool runs,
  required bool flashAttention,
  required KvQuant kvQuant,
}) {
  final cache = runs || !kvQuant.needsFlashAttention ? kvQuant : KvQuant.f16;
  return (flashAttention: runs && (flashAttention || cache.needsFlashAttention), kvQuant: cache);
}

const String kKoboldCompressedTurnsFlashOn = 'A compressed chat memory turns this on.';

KoboldLaunchConfig koboldAppConfig({
  required String modelPath,
  required KoboldAppSettings settings,
  KoboldModelFacts model = const KoboldModelFacts(),
  String mmprojPath = '',
}) {
  final manual = settings.layersManual;
  final runs = koboldFlashAttentionRuns(
    backend: settings.backend,
    rocm: settings.rocm,
    architecture: model.architecture,
    rocmFailedBefore: settings.rocmFlashAttentionFailed,
    riskAccepted: settings.flashAttentionRiskAccepted,
  );
  final pair = koboldFlashAndCache(runs: runs, flashAttention: settings.flashAttention, kvQuant: settings.kvQuant);
  return KoboldLaunchConfig(
    modelPath: modelPath,
    contextSize: settings.contextSize,
    batchSize: settings.batchSize,
    gpuLayers: manual ? settings.manualLayers : KoboldLaunchConfig.autoLayers,
    useMlock: settings.mlock && manual && !model.isMoe,
    kvQuant: pair.kvQuant,
    flashAttention: pair.flashAttention,
    backend: settings.backend,
    gpuId: settings.gpuId,
    mmprojPath: mmprojPath,
    moeExpertsOnCpu: manual && model.isMoe && !model.expertsShareGpuMemory,
  );
}

const int kKoboldFitPaddingMb = 1024;

const int kKoboldGreedyPaddingMb = 32;

const int kKoboldGreedyBelowMb = 512;

bool koboldPaddingIsGreedy(int? paddingMb) => (paddingMb ?? kKoboldFitPaddingMb) < kKoboldGreedyBelowMb;

int koboldAutofitPaddingMb({required bool greedy}) => greedy ? kKoboldGreedyPaddingMb : kKoboldFitPaddingMb;

KoboldLaunchConfig koboldGeneratedPreset({
  required String modelPath,
  required int contextSize,
  required int batchSize,
  required int threads,
  required bool greedyAllocation,
  required KvQuant kvQuant,
  required KoboldGpuBackend backend,
  required int? gpuId,
  required ContextManagementMode contextMode,
  required int smartCacheSlots,
  String mmprojPath = '',
  String? architecture,
  bool flashAttention = true,
  bool rocm = false,
  bool rocmFlashAttentionFailed = false,
  bool flashAttentionRiskAccepted = false,
  int? manualLayers,
  int moeCpuLayers = 0,
  bool? mmq,
  String draftModelPath = '',
  int? draftAmount,
  bool useMtp = false,
  bool contextShift = true,
  List<String> cudaOptions = const [],
  Map<String, dynamic> extras = const {},
}) {
  final pair = koboldFlashAndCache(
    runs: koboldFlashAttentionRuns(
      backend: backend,
      rocm: rocm,
      architecture: architecture,
      rocmFailedBefore: rocmFlashAttentionFailed,
      riskAccepted: flashAttentionRiskAccepted,
    ),
    flashAttention: flashAttention,
    kvQuant: kvQuant,
  );
  final manual = manualLayers != null;
  final moeCpu = manual && moeCpuLayers > 0;
  return KoboldLaunchConfig(
    modelPath: modelPath,
    contextSize: contextSize,
    batchSize: batchSize,
    threads: threads,
    gpuLayers: manualLayers ?? KoboldLaunchConfig.autoLayers,
    autofitPaddingMb: manual ? null : koboldAutofitPaddingMb(greedy: greedyAllocation),
    forceFit: !manual,
    flashAttention: pair.flashAttention,
    kvQuant: pair.kvQuant,
    backend: backend,
    gpuId: gpuId,
    contextMode: contextMode,
    smartCacheSlots: smartCacheSlots,
    mmprojPath: mmprojPath,
    moeExpertsOnCpu: moeCpu,
    moeCpuLayers: moeCpu ? moeCpuLayers : null,
    mmq: mmq,
    draftModelPath: draftModelPath,
    draftAmount: draftAmount,
    useMtp: useMtp,
    contextShift: contextShift,
    cudaOptions: cudaOptions,
    extras: {...extras}..remove('autofit'),
  );
}
