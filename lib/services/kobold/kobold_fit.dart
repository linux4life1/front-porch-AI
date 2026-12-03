// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/utils/utils.dart';

import 'kobold_app_config.dart';
import 'kobold_keeper_budget.dart';
import 'kobold_launch_config.dart';

const int kKoboldDesktopReserveMb = 512;

class KoboldMachine {
  const KoboldMachine({
    required this.backend,
    required this.totalGraphicsMb,
    required this.totalSystemMb,
    this.freeGraphicsMb,
    this.freeSystemMb,
  });

  final KoboldMemoryBackend backend;
  final int totalGraphicsMb;
  final int totalSystemMb;

  final int? freeGraphicsMb;
  final int? freeSystemMb;

  int get graphicsMb => freeGraphicsMb ?? (totalGraphicsMb - kKoboldDesktopReserveMb).clamp(0, totalGraphicsMb);

  int get systemMb => freeSystemMb ?? (totalSystemMb * 0.6).round();

  bool get unified => backend == KoboldMemoryBackend.metal;
}

class KoboldFit {
  const KoboldFit({
    required this.info,
    required this.fileSizeBytes,
    required this.contextSize,
    required this.batchSize,
    required this.backend,
    this.kvQuant = KvQuant.f16,
    this.slidingWindowOn = false,
    this.flashAttention = true,
    this.extraCardMb = 0,
  });

  final GGUFModelInfo info;
  final int fileSizeBytes;
  final int contextSize;
  final int batchSize;
  final KoboldMemoryBackend backend;
  final KvQuant kvQuant;
  final bool slidingWindowOn;
  final bool flashAttention;

  final int extraCardMb;

  bool get recurrent => info.recurrentStateBytes > 0;

  KoboldLoad load({int? gpuLayers, int moeCpuBlocks = 0}) => koboldLoad(
    info: info,
    fileSizeBytes: fileSizeBytes,
    contextSize: contextSize,
    batchSize: batchSize,
    cacheSizeFactor: kvQuant.sizeFactor,
    slidingWindowOn: slidingWindowOn,
    flashAttention: flashAttention,
    backend: backend,
    gpuLayers: gpuLayers,
    moeCpuBlocks: moeCpuBlocks,
  );

  KoboldLoad mostThatFits(int budgetMb) => koboldMostThatFits(
    info: info,
    fileSizeBytes: fileSizeBytes,
    contextSize: contextSize,
    batchSize: batchSize,
    cacheSizeFactor: kvQuant.sizeFactor,
    slidingWindowOn: slidingWindowOn,
    flashAttention: flashAttention,
    backend: backend,
    budgetMb: budgetMb - extraCardMb,
  );

  int get slotMb => smartCacheSlotMb(info, contextSize: contextSize, sizeFactor: kvQuant.sizeFactor);

  KoboldFit copyWith({int? contextSize, int? batchSize, KvQuant? kvQuant, int? extraCardMb}) => KoboldFit(
    info: info,
    fileSizeBytes: fileSizeBytes,
    contextSize: contextSize ?? this.contextSize,
    batchSize: batchSize ?? this.batchSize,
    backend: backend,
    kvQuant: kvQuant ?? this.kvQuant,
    slidingWindowOn: slidingWindowOn,
    flashAttention: flashAttention,
    extraCardMb: extraCardMb ?? this.extraCardMb,
  );
}

int koboldModelSystemMb(KoboldLoad load, KoboldMachine machine) =>
    machine.unified ? load.cardMb + load.ramMb : load.ramMb;

class KoboldAutoTuning {
  const KoboldAutoTuning({
    required this.batchSize,
    required this.load,
    required this.slots,
    required this.smartCache,
    this.chats = 0,
    this.recurrent = false,
  });

  final int batchSize;

  final KoboldLoad load;

  final ({int slots, SmartCacheLimit limit}) slots;

  final ({int asked, bool contextShift}) smartCache;

  final int chats;

  final bool recurrent;

  ({int asked, bool contextShift}) cacheSetting({required bool keeper}) =>
      keeper && !recurrent ? (asked: 0, contextShift: true) : smartCache;
}

const List<int> kKoboldAutoBatches = [512, 1024, 2048];

int koboldStartBatch(KoboldMachine machine) =>
    machine.backend == KoboldMemoryBackend.cuda && machine.totalGraphicsMb > 0 ? 1024 : 512;

int koboldBatchFloor(KoboldFit fit, KoboldMachine machine) =>
    fit.recurrent && machine.backend == KoboldMemoryBackend.vulkan ? 1024 : 512;

const int kKoboldBatch2048SpareMb = 2048;

List<int> koboldBatchCandidates(KoboldFit fit, KoboldMachine machine, {int paddingMb = kKoboldFitPaddingMb}) {
  final floor = koboldBatchFloor(fit, machine);
  if (machine.totalGraphicsMb <= 0) return [floor];
  final budget = _budget(machine, paddingMb);
  final base = _at(fit, machine, budget, 512);
  return [
    for (final b in kKoboldAutoBatches)
      if (b == floor ||
          (b > floor &&
              _noWorse(_at(fit, machine, budget, b), base, budget) &&
              (b < 2048 || _plentySpare(_at(fit, machine, budget, b), machine))))
        b,
  ];
}

bool _plentySpare(KoboldLoad l, KoboldMachine machine) =>
    l.allOnCard && machine.graphicsMb - l.cardMb >= kKoboldBatch2048SpareMb;

int _budget(KoboldMachine machine, int paddingMb) =>
    machine.unified ? machine.graphicsMb : machine.graphicsMb - paddingMb;

KoboldLoad _at(KoboldFit fit, KoboldMachine machine, int budget, int b) =>
    machine.unified ? fit.copyWith(batchSize: b).load() : fit.copyWith(batchSize: b).mostThatFits(budget);

const int _promptKinds = 3;

const int _recurrentPromptKinds = 7;

KoboldAutoTuning koboldAutoTuning(
  KoboldFit fit,
  KoboldMachine machine, {
  int paddingMb = kKoboldFitPaddingMb,
  int? batchSize,
  int? measured,
}) {
  final budget = _budget(machine, paddingMb);
  KoboldLoad at(int b) => _at(fit, machine, budget, b);
  final floor = koboldBatchFloor(fit, machine);
  final int batch;
  if (batchSize != null) {
    batch = batchSize < floor ? floor : batchSize;
  } else {
    final base = at(512);
    batch = [
      ?measured,
      koboldStartBatch(machine),
    ].firstWhere((b) => b == floor || (b > floor && _noWorse(at(b), base, budget)), orElse: () => floor);
  }
  final load = at(batch);
  final slots = suggestSmartCacheSlots(
    promptKinds: fit.recurrent ? _recurrentPromptKinds : _promptKinds,
    slotMb: fit.slotMb,
    freeRamMb: machine.systemMb,
    modelRamMb: koboldModelSystemMb(load, machine),
  );
  return KoboldAutoTuning(
    batchSize: batch,
    load: load,
    slots: slots,
    smartCache: koboldSmartCacheSetting(slots: slots.slots, recurrent: fit.recurrent),
    recurrent: fit.recurrent,
    chats: fit.recurrent
        ? 0
        : koboldKeeperRoom((
            slotMb: fit.slotMb,
            freeRamMb: machine.systemMb,
            modelRamMb: koboldModelSystemMb(load, machine),
          )),
  );
}

bool _noWorse(KoboldLoad l, KoboldLoad base, int budget) {
  if (l.cardMb > budget) return false;
  if (l.gpuLayers != base.gpuLayers) return l.gpuLayers > base.gpuLayers;
  return l.expertBlocksOnCard >= base.expertBlocksOnCard;
}

KoboldLoad koboldPlacedLoad(KoboldFit fit, KoboldAutoTuning tuning, {int? gpuLayers, int moeCpuBlocks = 0}) =>
    gpuLayers == null
    ? tuning.load
    : fit.copyWith(batchSize: tuning.batchSize).load(gpuLayers: gpuLayers, moeCpuBlocks: moeCpuBlocks);
