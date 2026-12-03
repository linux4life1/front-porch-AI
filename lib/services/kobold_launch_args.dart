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
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/gpu_backend_resolver.dart';
import 'package:front_porch_ai/services/kobold/kobold.dart';
import 'package:front_porch_ai/services/kobold_admin_swap.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/utils/utils.dart';
import 'package:path/path.dart' as p;

Future<List<String>> buildKoboldLaunchArgs({
  required StorageService storage,
  required String executablePath,
  required String modelPath,
  required String? kcppsPath,
  required String? mmprojPath,
  required int port,
  required int gpuLayers,
  required int contextSize,
  required bool useVulkan,
  required bool useCublas,
  required bool useMetal,
  required bool useRocm,
  HardwareInfo? hardware,
  Future<HardwareInfo?> Function()? awaitHardware,
  FreeMemoryMb? free,
  void Function(String note)? onNote,
  void Function(KoboldStagedRole staged)? onStaged,
}) async {
  final staged = await stageKoboldRole(
    storage: storage,
    executablePath: executablePath,
    name: kStagedChatConfig,
    modelPath: modelPath,
    kcppsPath: kcppsPath,
    mmprojPath: mmprojPath,
    gpuLayers: gpuLayers,
    contextSize: contextSize,
    useVulkan: useVulkan,
    useCublas: useCublas,
    useMetal: useMetal,
    useRocm: useRocm,
    hardware: hardware,
    awaitHardware: awaitHardware,
    free: free,
    onNote: onNote,
  );
  onStaged?.call(staged);
  final adminDir = koboldAdminDirFor(storage);
  return [
    '--config',
    staged.path,
    '--port',
    port.toString(),
    if (adminDir.isNotEmpty) ...['--admin', '--admindir', adminDir],
  ];
}

Future<KoboldStagedRole> stageKoboldRole({
  required StorageService storage,
  required String executablePath,
  required String name,
  required String modelPath,
  required String? kcppsPath,
  required String? mmprojPath,
  required int gpuLayers,
  required int contextSize,
  required bool useVulkan,
  required bool useCublas,
  required bool useMetal,
  required bool useRocm,
  HardwareInfo? hardware,
  Future<HardwareInfo?> Function()? awaitHardware,
  FreeMemoryMb? free,
  void Function(String note)? onNote,
  KoboldKnobs? trial,
}) async {
  final version = await KoboldBinaryVersion.versionFor(executablePath);
  final config = await koboldLaunchMap(
    storage: storage,
    modelPath: modelPath,
    kcppsPath: kcppsPath,
    mmprojPath: mmprojPath,
    gpuLayers: gpuLayers,
    contextSize: contextSize,
    useVulkan: useVulkan,
    useCublas: useCublas,
    useMetal: useMetal,
    useRocm: useRocm,
    hardware: hardware,
    awaitHardware: awaitHardware,
    free: free,
    engineVersion: version,
    onNote: onNote,
    trial: trial,
  );
  config['host'] = kKoboldHost;
  config['adminunloadtimeout'] = kKoboldAdminUnloadTimeout;
  final adminDir = koboldAdminDirFor(storage);
  final json = encodeKcpps(config);
  final context = koboldExpectedContext(config);
  if (name == kStagedChatConfig && context != null) {
    storage.backendSettings.setEngineContextSize(context);
  }
  final file = await stageKoboldConfig(adminDir.isNotEmpty ? adminDir : Directory.systemTemp.path, name, json);
  return KoboldStagedRole(
    filename: name,
    path: file.path,
    key: json,
    modelPath: kcppsModelOf(config),
    kcppsPath: kcppsPath ?? '',
    expectedModel: koboldExpectedModelName(config),
    contextSize: koboldExpectedContext(config),
  );
}

Future<Map<String, dynamic>> koboldLaunchMap({
  required StorageService storage,
  required String modelPath,
  required String? kcppsPath,
  required String? mmprojPath,
  required int gpuLayers,
  required int contextSize,
  required bool useVulkan,
  required bool useCublas,
  required bool useMetal,
  required bool useRocm,
  HardwareInfo? hardware,
  Future<HardwareInfo?> Function()? awaitHardware,
  FreeMemoryMb? free,
  String? engineVersion,
  void Function(String note)? onNote,
  KoboldKnobs? trial,
}) async {
  final mmproj = mmprojPath != null && mmprojPath.isNotEmpty && File(mmprojPath).existsSync() ? mmprojPath : '';

  if (kcppsPath != null) {
    storage.backendSettings.pauseMmqLearning();
    final read = await readKoboldPreset(kcppsPath);
    if (onNote != null && kcppsSwaLeftToKobold(read.raw)) {
      final loading = modelPath.isNotEmpty ? modelPath : kcppsModelOf(read.raw, engineDir: storage.binDir.path);
      if ((await koboldModelHeader(loading))?.hasSlidingWindow ?? false) {
        onNote(kSwaLeftToKoboldNote);
      }
    }
    return kcppsPresetLaunchMap(
      read.raw,
      modelPath: modelPath,
      mmprojPath: mmproj,
      onNote: onNote,
      flashAttentionOff: useRocm && storage.backendSettings.rocmFlashAttentionFailed,
      engineDir: storage.binDir.path,
    );
  }

  final b = storage.backendSettings;
  final (:gpu, :machine) = await _backendFor(
    useVulkan: useVulkan,
    useCublas: useCublas,
    useMetal: useMetal,
    useRocm: useRocm,
    storage: storage,
    hardware: hardware,
    awaitHardware: awaitHardware,
  );
  final knobs =
      trial ?? await koboldMeasuredKnobs(storage, model: modelPath, card: machine?.gpuName ?? '', backend: gpu.label);
  final bool? mmq;
  if (machine == null || gpu.backend != KoboldGpuBackend.cuda) {
    b.pauseMmqLearning();
    mmq = null;
  } else if (knobs != null) {
    b.pauseMmqLearning();
    mmq = knobs.mmq;
  } else {
    mmq = b.mmqForLaunch(machine.gpuName, engineVersion);
  }
  final info = await koboldModelHeader(modelPath);
  final note = koboldFlashAttentionNote(
    backend: gpu.backend,
    rocm: gpu.rocm,
    architecture: info?.architecture,
    rocmFailedBefore: b.rocmFlashAttentionFailed,
    riskAccepted: b.gemma4VulkanFlashAttention,
  );
  if (note != null) onNote?.call(note);
  final config = koboldAppConfig(
    modelPath: modelPath,
    mmprojPath: mmproj,
    settings: KoboldAppSettings(
      contextSize: contextSize,
      batchSize: b.blasBatchSize,
      layersManual: b.gpuLayersManual,
      manualLayers: gpuLayers,
      backend: gpu.backend,
      gpuId: gpu.gpuId,
      rocm: gpu.rocm,
      flashAttention: knobs?.flashAttention ?? b.flashAttentionEnabled,
      kvQuant: b.kvQuant,
      mlock: knobs?.mlock ?? b.mlockEnabled,
      rocmFlashAttentionFailed: b.rocmFlashAttentionFailed,
      flashAttentionRiskAccepted: b.gemma4VulkanFlashAttention,
    ),
    model: KoboldModelFacts(
      isMoe: info?.isMoe ?? false,
      expertsShareGpuMemory: gpu.unified,
      architecture: info?.architecture,
    ),
  );
  if (config.flashAttention && koboldFlashAttentionRisky(backend: gpu.backend, architecture: info?.architecture)) {
    onNote?.call('Flash attention is on. $kKoboldFlashAttentionCrashWarning');
  }
  final tuned = await _tunedForMachine(
    config.copyWith(useMmap: knobs?.mmap),
    info: info,
    gpu: gpu,
    hardware: machine,
    free: free,
    batchAutomatic: trial != null || b.batchAutomatic,
    measured: knobs?.batch,
    mmq: mmq,
    keeper: !b.keeperFailedFor(engineVersion, p.basename(modelPath)),
    onNote: onNote,
  );
  return kcppsMap(
    KoboldBinaryVersion.splitsBatch(engineVersion) ? tuned.copyWith(logicalBatchSize: kKoboldLogicalBatch) : tuned,
  );
}

Future<KoboldLaunchConfig> _tunedForMachine(
  KoboldLaunchConfig config, {
  required GGUFModelInfo? info,
  required KoboldBackendChoice gpu,
  required HardwareInfo? hardware,
  required FreeMemoryMb? free,
  required bool batchAutomatic,
  required bool? mmq,
  required bool keeper,
  int? measured,
  void Function(String note)? onNote,
}) async {
  final withMmq = mmq == null ? config : config.copyWith(mmq: mmq);
  if (info == null || hardware == null) return withMmq;
  final int fileSize;
  try {
    fileSize = await File(config.modelPath).length();
  } on FileSystemException {
    return withMmq;
  }
  final tuning = koboldAutoTuning(
    KoboldFit(
      info: info,
      fileSizeBytes: fileSize,
      contextSize: config.contextSize,
      batchSize: config.batchSize,
      backend: gpu.memory,
      kvQuant: config.kvQuant,
      flashAttention: config.flashAttention,
    ),
    gpu.machineFor(hardware, free),
    batchSize: gpu.fixedBatch(automatic: batchAutomatic, chosen: config.batchSize),
    measured: measured,
  );
  if (!keeper && !tuning.recurrent) onNote?.call(kKeeperFailedNote);
  final cache = tuning.cacheSetting(keeper: keeper);
  return withMmq.copyWith(batchSize: tuning.batchSize, smartCacheSlots: cache.asked, contextShift: cache.contextShift);
}

Future<({KoboldBackendChoice gpu, HardwareInfo? machine})> _backendFor({
  required bool useVulkan,
  required bool useCublas,
  required bool useMetal,
  required bool useRocm,
  required StorageService storage,
  required HardwareInfo? hardware,
  required Future<HardwareInfo?> Function()? awaitHardware,
}) async {
  final b = storage.backendSettings;
  final cublas = useCublas ? true : b.useCublas;
  final vulkan = useVulkan ? true : b.useVulkan;
  final rocm = useRocm ? true : b.useRocm;
  final metal = useMetal ? true : b.useMetal;
  final automatic = GpuBackendResolver.isAutomatic(
    userCublas: cublas,
    userVulkan: vulkan,
    userRocm: rocm,
    userMetal: metal,
  );
  final machine = hardware ?? (automatic ? await awaitHardware?.call() : null);
  final gpu = koboldBackendFor(
    hardware: machine,
    cublas: cublas,
    vulkan: vulkan,
    rocm: rocm,
    metal: metal,
    gpuId: b.gpuId,
  );
  return (gpu: gpu, machine: machine);
}

final Map<String, ({int size, DateTime modified, GGUFModelInfo? info})> _headersRead = {};

Future<GGUFModelInfo?> koboldModelHeader(String modelPath) async {
  if (modelPath.isEmpty) return null;
  try {
    final stat = await File(modelPath).stat();
    final known = _headersRead[modelPath];
    if (known != null && known.size == stat.size && known.modified == stat.modified) {
      return known.info;
    }
    final info = await GGUFParser.getModelArchitectureInfo(modelPath);
    _headersRead[modelPath] = (size: stat.size, modified: stat.modified, info: info);
    return info;
  } catch (e) {
    debugPrint('[Kobold] the model header could not be read: $e');
    return null;
  }
}
