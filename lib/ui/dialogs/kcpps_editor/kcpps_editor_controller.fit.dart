// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

part of 'kcpps_editor_controller.dart';

const int kKcppsContextMin = 2048;

extension KcppsEditorFit on KcppsEditorController {
  bool get recurrent => (info?.recurrentStateBytes ?? 0) > 0;

  bool get unified => unifiedMemory;

  KoboldBackendChoice get backendChoice => koboldBackendFor(
    hardware: hardware.hardwareInfo,
    rocm: storage.backendSettings.useRocm,
    unified: unified,
    preset: draft.backend,
    presetGpuId: draft.gpuId,
  );

  bool get rocm => backendChoice.rocm;

  bool get hasCard => backendChoice.onCard;

  bool get mmqApplies => draft.backend == KoboldGpuBackend.cuda;

  bool get flashAttentionRuns => flashAttentionRunsIf(riskAccepted: draft.flashAttention);

  bool get flashAttentionAllowed => flashAttentionRunsIf(riskAccepted: true);

  bool flashAttentionRunsIf({required bool riskAccepted}) => koboldFlashAttentionRuns(
    backend: draft.backend,
    rocm: rocm,
    architecture: info?.architecture,
    rocmFailedBefore: storage.backendSettings.rocmFlashAttentionFailed,
    riskAccepted: riskAccepted,
  );

  bool get flashAttentionRisky => koboldFlashAttentionRisky(backend: draft.backend, architecture: info?.architecture);

  String? get flashAttentionNote => koboldFlashAttentionNote(
    backend: draft.backend,
    rocm: rocm,
    architecture: info?.architecture,
    rocmFailedBefore: storage.backendSettings.rocmFlashAttentionFailed,
    riskAccepted: true,
  );

  bool get swaLeftToKobold => draft.slidingWindowLeft && hasSlidingWindow;

  bool get swaLeftWarns => swaLeftToKobold && kcppsSwaLeftToKobold(draft.swaLeftAsWritten!);

  KoboldLaunchConfig get config => draft.toConfig(
    recurrent: recurrent,
    rocm: rocm,
    rocmFlashAttentionFailed: storage.backendSettings.rocmFlashAttentionFailed,
    architecture: info?.architecture,
    hasSlidingWindow: hasSlidingWindow,
  );

  int get paddingMb => koboldAutofitPaddingMb(greedy: draft.greedy);

  int get layerCount => (info?.nLayers ?? 0) + 1;

  int get maxContext =>
      [koboldContextMost(info?.contextLength), draft.contextSize, kKcppsContextMin].reduce((a, b) => a > b ? a : b);

  int get cards => koboldCardsUsed(config, machineCards: hardware.hardwareInfo?.cardCount);

  KoboldMachine? get machine {
    final hw = hardware.hardwareInfo;
    return hw == null ? null : backendChoice.machineFor(hw, free, cards: cards);
  }

  KoboldFit? get fit {
    final model = info;
    final bytes = fileBytes;
    if (model == null || bytes == null) return null;
    final c = config;
    final base = KoboldFit(
      info: model,
      fileSizeBytes: bytes,
      contextSize: c.contextSize,
      batchSize: c.batchSize,
      backend: backendChoice.memory,
      kvQuant: c.kvQuant,
      slidingWindowOn: c.contextMode == ContextManagementMode.slidingWindowAttention,
      flashAttention: c.flashAttention,
    );
    final spread = (cards - 1) * base.load().computeMb;
    final helper = draftModelInfo;
    final helperBytes = draftModelBytes;
    if (helper == null || helperBytes == null) {
      return spread > 0 ? base.copyWith(extraCardMb: spread) : base;
    }
    final extra = KoboldFit(
      info: helper,
      fileSizeBytes: helperBytes,
      contextSize: c.contextSize,
      batchSize: c.batchSize,
      backend: backendChoice.memory,
      kvQuant: c.kvQuant,
      flashAttention: c.flashAttention,
    ).load();
    return base.copyWith(extraCardMb: spread + extra.cardMb - extra.overheadMb);
  }

  KoboldPlacement get placement =>
      draft.manual ? KoboldPlacement.manual(draft.gpuLayers, draft.moeCpuLayers) : const KoboldPlacement.automatic();

  KoboldFitView? get view {
    final f = fit;
    final m = machine;
    if (f == null || m == null || !hasCard) return null;
    return koboldFitView(f, m, placement, paddingMb: paddingMb);
  }

  ({int slots, SmartCacheLimit limit})? get suggestedSlots {
    final f = fit;
    final m = machine;
    if (f == null || m == null) return null;
    return koboldAutoTuning(f, m, paddingMb: paddingMb, batchSize: draft.batchSize).slots;
  }

  int? get slotMb => fit?.slotMb;

  int get slotsMade {
    final w = koboldSmartCacheSetting(slots: draft.slots, recurrent: recurrent);
    return koboldSmartCacheSlots(
      asked: w.asked,
      recurrent: recurrent,
      fastForward: !slidingWindowOn,
      contextShift: w.contextShift,
    );
  }

  String get plainWords => kcppsPlainWords(
    config,
    recurrent: recurrent,
    shortOfMemory: suggestedSlots?.limit == SmartCacheLimit.noRoom,
    machineCards: hardware.hardwareInfo?.cardCount,
    swaLeftToKobold: swaLeftWarns,
  );

  List<String> get modelFacts => info == null ? const [] : koboldModelFacts(info!);

  String get cardName {
    final short = koboldCardShortName(hardware.hardwareInfo?.gpuName ?? '');
    return !hasCard || short.isEmpty ? 'this computer' : 'your $short';
  }

  String get freeLine {
    final hw = hardware.hardwareInfo;
    if (hw == null || !hasCard) return '';
    String gb(int mb) => (mb / 1024).toStringAsFixed(mb % 1024 == 0 ? 0 : 1);
    final freeMb = free?.graphics;
    if (freeMb == null && hw.vramMb <= 0) return kGraphicsMemoryUnknown;
    if (unified) {
      return '${gb(freeMb ?? hw.vramMb)} GB the graphics may use, of '
          '${gb(hw.ramMb)} GB';
    }
    if (cards > 1) {
      return '${gb(hw.vramMb + (cards - 1) * hw.smallestCardMb)} GB on $cards '
          'cards';
    }
    return freeMb == null
        ? '${gb(hw.vramMb)} GB on the card'
        : '${gb(freeMb)} GB free of ${gb(hw.vramMb)} GB (the rest is your '
              'desktop)';
  }

  void useLargestThatFits() {
    final fix = view?.fix;
    if (fix == null) return;
    edit((d) => d.copyWith(manual: true, gpuLayers: fix.gpuLayers, moeCpuLayers: fix.moeCpuLayers));
  }
}

extension KcppsEditorOwnMoe on KcppsEditorController {
  bool get saveReplacesOwnMoe {
    final raw = _raw;
    final opened = _opened;
    if (raw == null || opened == null) return false;
    int layers(Object? v) => (v is num ? v.toInt() : int.tryParse('${v ?? ''}'.trim())) ?? 0;
    final own = layers(raw['moecpu']);
    if (own <= 0 || layers(opened['moecpu']) == own) return false;
    return layers(kcppsMergeEdits(raw, opened, _map())['moecpu']) != own;
  }
}

extension KcppsEditorCache on KcppsEditorController {
  int? cacheMbFor(KvQuant q) {
    final f = fit;
    if (f == null) return null;
    final l = f.copyWith(kvQuant: q).load();
    return l.cacheMb + l.ramCacheMb;
  }
}
