// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:path/path.dart' as p;

import 'package:front_porch_ai/utils/utils.dart';

import 'kcpps_codec.dart';
import 'kobold_chat_template.dart';
import 'kobold_context_verdict.dart';
import 'kobold_launch_config.dart';

String koboldModelName(String path) {
  final words = p.basenameWithoutExtension(path).split(RegExp(r'[-_ ]+')).where((w) => w.isNotEmpty).toList();
  final quant = RegExp(r'^(ud|i?q\d.*|f16|f32|bf16|mxfp4|gguf)$', caseSensitive: false);
  final cut = words.indexWhere(quant.hasMatch);
  final kept = cut <= 0 ? words : words.sublist(0, cut);
  return kept.isEmpty ? p.basename(path) : kept.join(' ');
}

String koboldCardShortName(String gpuName) {
  if (gpuName.isEmpty || gpuName == 'Unknown GPU') return '';
  return gpuName
      .replaceAll(RegExp(r'\((R|TM)\)', caseSensitive: false), '')
      .replaceFirst(RegExp(r'^NVIDIA\s+', caseSensitive: false), '')
      .replaceFirst(RegExp(r'\s+\d+\s*GB$', caseSensitive: false), '')
      .trim();
}

String kcppsShortLine(KcppsRead read) {
  if (read is KcppsBroken) return 'Cannot be read: ${read.reason}';
  final ok = read as KcppsOk;
  final c = ok.config;
  final unmanaged = ok.unmanagedKeys.where((key) => !kcppsIsTemplateKey(key)).toList();
  if (unmanaged.isNotEmpty) {
    final model = c.modelPath.isEmpty ? 'No model' : koboldModelName(c.modelPath);
    final n = unmanaged.length;
    return '$model · $n ${n == 1 ? 'setting' : 'settings'} this app does not '
        'manage';
  }
  final swa = c.contextMode == ContextManagementMode.slidingWindowAttention;
  final notable = [
    if (!c.layersAreAutomatic) '${c.gpuLayers} layers on the card',
    if (swa) 'sliding window on',
    if (c.kvQuant != KvQuant.f16 && c.kvQuant != KvQuant.bf16) '${kvQuantWords(c.kvQuant)} chat memory',
    if (!swa) c.smartCacheSlots > 0 ? '${c.smartCacheSlots} smart cache slots' : 'smart cache off',
  ];
  return [
    '${c.contextSize ~/ 1024}k chat',
    if (c.layersAreAutomatic && notable.length < 2) 'fitted to the card',
    ...notable,
  ].take(3).join(' · ');
}

String kvQuantWords(KvQuant q) => switch (q) {
  KvQuant.f16 || KvQuant.bf16 => 'Full',
  KvQuant.q8_0 => '8-bit',
  KvQuant.q5_1 => '5-bit',
  KvQuant.q4_0 => '4-bit',
};

const kGraphicsMemoryUnknown = 'Graphics memory not detected — fit unknown';

String koboldMemoryWords(int mb) => mb >= 1024 && mb % 1024 == 0
    ? '${mb ~/ 1024} GB'
    : mb >= 1024
    ? '${(mb / 1024).toStringAsFixed(1)} GB'
    : '$mb MB';

int koboldCardsUsed(KoboldLaunchConfig c, {int? machineCards}) {
  final machine = machineCards == null || machineCards < 1 ? null : machineCards;
  final named = 1 + c.moreGpuIds.length;
  return switch (c.backend) {
    KoboldGpuBackend.vulkan => machine == null || named <= machine ? named : machine,
    KoboldGpuBackend.cuda when c.gpuId == null || c.cudaOptions.contains('all') => machine ?? 1,
    _ => 1,
  };
}

String koboldSpreadWords(KoboldLaunchConfig c, int cards) {
  final ids = [?c.gpuId, ...c.moreGpuIds];
  final which = c.backend == KoboldGpuBackend.vulkan && ids.length > 1
      ? 'graphics cards ${ids.take(ids.length - 1).join(', ')} and ${ids.last}'
      : 'all $cards graphics cards';
  final split = c.extras['tensor_split'];
  String n(Object? v) => v is num && v == v.roundToDouble() ? '${v.toInt()}' : '$v';
  final ratio = split is List && split.length > 1 ? ', split ${split.map(n).join(' to ')}' : '';
  return 'Spread over $which$ratio.';
}

String kcppsPlainWords(
  KoboldLaunchConfig c, {
  bool recurrent = false,
  bool shortOfMemory = false,
  int? machineCards,
  bool swaLeftToKobold = false,
}) {
  final model = c.modelPath.isEmpty ? 'the model chosen in Settings' : koboldModelName(c.modelPath);
  final out = <String>[];
  final cards = koboldCardsUsed(c, machineCards: machineCards);
  final card = cards > 1 ? 'cards' : 'card';
  if (c.layersAreAutomatic) {
    final spare = c.autofitPaddingMb;
    out.add(
      'Loads $model and lets KoboldCpp fit it to your $card'
      '${spare == null ? '' : ', keeping ${koboldMemoryWords(spare)} spare'}.',
    );
  } else {
    final experts = c.moeExpertsOnCpu
        ? ', with the experts of '
              '${c.moeCpuLayers == null || c.moeCpuLayers! >= 999 ? 'every layer' : 'the first ${c.moeCpuLayers} layers'}'
              ' in system memory'
        : '';
    out.add('Loads $model with ${c.gpuLayers} layers on the $card$experts.');
  }
  final swa = c.contextMode == ContextManagementMode.slidingWindowAttention;
  final size = switch (c.kvQuant) {
    KvQuant.f16 || KvQuant.bf16 => 'at full size',
    final q => 'at ${kvQuantWords(q)}',
  };
  out.add(
    'It sees ${koboldTokens(c.contextSize)} tokens of chat, keeps chat '
    'memory $size, reads ${koboldTokens(c.batchSize)} tokens at a time, and '
    '${swa ? 'reads the whole chat again for every reply' : 'starts replies fast on long chats'}.',
  );
  if (swaLeftToKobold) out.add(kSwaLeftToKoboldNote);
  if (!swa) {
    final slots = koboldSmartCacheSlots(
      asked: c.smartCacheSlots,
      recurrent: recurrent,
      fastForward: true,
      contextShift: c.contextShift,
    );
    out.add(
      slots > 0
          ? '$slots smart cache slots: going back to another chat is quick.'
          : 'No smart cache slots${shortOfMemory ? ': this computer is short of memory' : ''}.',
    );
  }
  if (cards > 1) out.add(koboldSpreadWords(c, cards));
  if (!c.flashAttention) out.add('Flash attention is off.');
  if (c.mmq == false) out.add('MMQ is off.');
  final drafts = c.draftModelPath.isNotEmpty || c.useMtp;
  if (c.draftModelPath.isNotEmpty) {
    out.add('${koboldModelName(c.draftModelPath)} guesses ahead to write faster.');
  }
  if (c.useMtp) {
    out.add("The model's own draft heads guess ahead to write faster.");
  }
  if (drafts) {
    out.add(
      'It guesses ${c.draftAmount ?? 4} tokens at a time, and answers one '
      'request at a time while it does.',
    );
  }
  if (c.mmprojPath.isNotEmpty) {
    out.add(c.mmprojOnCpu ? 'It can see pictures, with the vision file in system memory.' : 'It can see pictures.');
  }
  if (drafts && c.mmprojPath.isNotEmpty) {
    out.add('Guessing ahead and a vision file should not be used together.');
  }
  return out.join(' ');
}

List<String> koboldModelFacts(GGUFModelInfo info) {
  final blocks = info.nLayers;
  final cached = info.kvLayers?.length ?? blocks;
  return [
    if (info.isMoe)
      'Mixture of experts: ${info.expertCount}, '
          '${info.expertUsedCount ?? '?'} used per token',
    if (info.recurrentStateBytes > 0 && cached < blocks)
      'Hybrid: ${blocks - cached} of $blocks layers keep no chat memory',
    info.hasSlidingWindow ? 'Sliding window: ${koboldTokens(info.slidingWindow!)} tokens' : 'No sliding window',
    if (info.contextLength != null) 'Made for ${koboldTokens(info.contextLength!)} tokens',
  ];
}
