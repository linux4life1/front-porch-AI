// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/utils/utils.dart';

import 'kobold_app_config.dart';
import 'kobold_backend_choice.dart';
import 'kobold_context_verdict.dart';
import 'kobold_fit.dart';
import 'kobold_keeper_budget.dart';
import 'kobold_speed_plan.dart';

class KoboldStatusFacts {
  const KoboldStatusFacts({
    required this.lines,
    required this.choices,
    required this.verdicts,
    required this.largestGood,
    required this.batch,
    this.warning,
  });

  final List<String> lines;
  final List<int> choices;
  final Map<int, KoboldContextVerdict> verdicts;
  final int? largestGood;

  final String? warning;

  final int batch;

  static KoboldStatusFacts? of({
    required StorageService storage,
    required HardwareInfo? hardware,
    required FreeMemoryMb? free,
    required GGUFModelInfo? info,
    required int? bytes,
    bool? unified,
    KoboldKnobs? measured,
  }) {
    if (info == null || bytes == null || hardware == null) return null;
    final b = storage.backendSettings;
    final gpu = koboldBackendFor(
      hardware: hardware,
      cublas: b.useCublas,
      vulkan: b.useVulkan,
      rocm: b.useRocm,
      metal: b.useMetal,
      gpuId: b.gpuId,
      unified: unified,
    );
    final config = koboldAppConfig(
      modelPath: '',
      settings: KoboldAppSettings(
        contextSize: b.contextSize,
        batchSize: b.blasBatchSize,
        layersManual: b.gpuLayersManual,
        manualLayers: b.gpuLayers,
        backend: gpu.backend,
        gpuId: gpu.gpuId,
        rocm: gpu.rocm,
        flashAttention: measured?.flashAttention ?? b.flashAttentionEnabled,
        kvQuant: b.kvQuant,
        mlock: measured?.mlock ?? b.mlockEnabled,
        rocmFlashAttentionFailed: b.rocmFlashAttentionFailed,
        flashAttentionRiskAccepted: b.gemma4VulkanFlashAttention,
      ),
      model: KoboldModelFacts(isMoe: info.isMoe, expertsShareGpuMemory: gpu.unified, architecture: info.architecture),
    );
    final byHand = !config.layersAreAutomatic;
    final gpuLayers = byHand ? config.gpuLayers : null;
    final moeCpuBlocks = config.moeExpertsOnCpu ? info.nLayers : 0;
    final fit = KoboldFit(
      info: info,
      fileSizeBytes: bytes,
      contextSize: config.contextSize,
      batchSize: config.batchSize,
      backend: gpu.memory,
      kvQuant: config.kvQuant,
      flashAttention: config.flashAttention,
    );
    final machine = gpu.machineFor(hardware, free);
    final batch = gpu.fixedBatch(automatic: b.batchAutomatic, chosen: b.blasBatchSize);
    final tuning = koboldAutoTuning(fit, machine, batchSize: batch, measured: measured?.batch);
    final choices = koboldContextChoices(current: b.contextSize, modelMax: info.contextLength);
    final verdicts = koboldContextVerdicts(
      fit: fit,
      machine: machine,
      choices: choices,
      batchSize: batch,
      measured: measured?.batch,
      gpuLayers: gpuLayers,
      moeCpuBlocks: moeCpuBlocks,
    );
    final load = koboldPlacedLoad(fit, tuning, gpuLayers: gpuLayers, moeCpuBlocks: moeCpuBlocks);
    final slots = koboldSmartCacheSlots(
      asked: tuning.smartCache.asked,
      recurrent: fit.recurrent,
      fastForward: true,
      contextShift: tuning.smartCache.contextShift,
    );
    final setUp = byHand ? 'Set up by hand in Advanced settings.' : 'Set up for this computer automatically.';
    return KoboldStatusFacts(
      lines: [
        '$setUp ${_pace(load, machine, gpu.onCard, byHand: byHand)}',
        'Replies on long chats start fast.',
        (!tuning.recurrent ? koboldKeeperChats(recent: b.keepRecentChats, room: tuning.chats) >= 2 : slots > 0)
            ? 'Going back to another chat is quick.'
            : 'Going back to another chat takes a moment to catch up.',
      ],
      choices: choices,
      verdicts: {for (final v in verdicts.verdicts) v.contextSize: v},
      largestGood: verdicts.largestGood,
      batch: tuning.batchSize,
      warning: koboldShortModelWarning(info.contextLength),
    );
  }

  Map<String, dynamic> toJson(int current) => {
    'lines': lines,
    'context': current,
    'choices': choices,
    'largestGood': largestGood,
    'warning': warning,
    'verdicts': {
      for (final c in choices)
        if (verdicts[c] case final v?)
          '$c': () {
            final words = koboldContextWords(v, largestGood: largestGood, isCurrent: c == current);
            return {'outcome': v.outcome.name, 'title': words.title, 'text': words.text};
          }(),
    },
  };

  static String _pace(KoboldLoad l, KoboldMachine m, bool onCard, {bool byHand = false}) {
    if (!onCard) {
      return 'There is no graphics card it can use, so replies come slowly.';
    }
    if (m.totalGraphicsMb <= 0) {
      return "Your graphics card's memory could not be read, so how fast "
          'replies come is unknown.';
    }
    if (m.unified) {
      return l.cardMb <= m.graphicsMb
          ? "The model fits in this Mac's memory, so replies come quickly."
          : "The model barely fits in this Mac's memory, so replies may be "
                'slow.';
    }
    if (byHand && l.cardMb > m.graphicsMb) {
      return 'As set, it does not fit on your graphics card, so it may not '
          'load.';
    }
    if (l.allOnCard) {
      return 'The whole model fits on your graphics card, so replies come '
          'quickly.';
    }
    if (byHand) {
      return l.gpuLayers == l.layerCount
          ? 'Some of the model runs from system memory, so replies come at '
                'about reading pace.'
          : 'Much of the model runs from system memory, so replies come '
                'slowly.';
    }
    return l.gpuLayers == l.layerCount
        ? 'The model is bigger than your graphics card, so replies come at '
              'about reading pace.'
        : 'The model is much bigger than your graphics card, so replies '
              'come slowly.';
  }
}
