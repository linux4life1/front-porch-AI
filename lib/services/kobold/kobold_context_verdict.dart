// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/utils/utils.dart';

import 'kobold_fit.dart';

const int kKoboldContextFloor = 16384;

const List<int> kKoboldContextChoices = [16384, 32768, 65536, 131072];

const String kKoboldContextFloorWords =
    '16,384 or more. Below that is not recommended or supported: '
    'characters remember very little of the chat.';

String? koboldReplyFillsContextWarning({required int context, required int maxOutput}) =>
    context <= 0 || maxOutput < context
    ? null
    : 'Max output tokens (${koboldTokens(maxOutput)}) takes up the whole '
          'context (${koboldTokens(context)} tokens), leaving no room for the '
          'character or the chat. Lower it, or raise the context.';

const int kKoboldContextMin = 512;
const int kKoboldContextMax = 1048576;

const Duration kKoboldContextReloadDelay = Duration(milliseconds: 1500);

enum KoboldContextOutcome { tooSmall, likeNow, faster, littleSlower, slower, tooBig }

class KoboldContextVerdict {
  const KoboldContextVerdict({
    required this.contextSize,
    required this.outcome,
    this.verySlow = false,
    this.outOfMemory = false,
    this.faster = false,
  });

  final int contextSize;
  final KoboldContextOutcome outcome;

  final bool verySlow;

  final bool outOfMemory;

  final bool faster;
}

int koboldContextMost(int? modelMax) => modelMax != null && modelMax > 0 ? modelMax : kKoboldContextChoices.last;

List<int> koboldContextChoices({required int current, int? modelMax}) {
  final most = koboldContextMost(modelMax);
  return {
    for (final c in kKoboldContextChoices)
      if (c <= most) c,
    most,
    current,
  }.toList()..sort();
}

String? koboldShortModelWarning(int? modelMax) => modelMax == null || modelMax <= 0 || modelMax >= kKoboldContextFloor
    ? null
    : 'This model was made for ${koboldTokens(modelMax)} tokens of chat. '
          'Front Porch needs at least ${koboldTokens(kKoboldContextFloor)}, so '
          'it may not work well here. A model made for longer chats is '
          'recommended.';

({List<KoboldContextVerdict> verdicts, int? largestGood}) koboldContextVerdicts({
  required KoboldFit fit,
  required KoboldMachine machine,
  required List<int> choices,
  int? batchSize,
  int? measured,
  int? gpuLayers,
  int moeCpuBlocks = 0,
}) {
  KoboldLoad placed(KoboldFit f) => koboldPlacedLoad(
    f,
    koboldAutoTuning(f, machine, batchSize: batchSize, measured: measured),
    gpuLayers: gpuLayers,
    moeCpuBlocks: moeCpuBlocks,
  );
  final now = placed(fit);
  final nowCost = _cost(now, fit, machine);
  final nowSystem = _cost(now, fit, machine, systemOnly: true);
  final nowShort = _shortMb(now, machine);
  final verdicts = <KoboldContextVerdict>[];
  int? largestGood;
  for (final c in choices) {
    final load = placed(fit.copyWith(contextSize: c));
    final pace = _cost(load, fit, machine) / nowCost;
    final overflow = gpuLayers != null && !machine.unified && load.cardMb > machine.graphicsMb;
    final outOfMemory = machine.unified
        ? load.cardMb > machine.graphicsMb
        : load.ramCacheMb > machine.systemMb || overflow;
    final moreFromSystem = _cost(load, fit, machine, systemOnly: true) > nowSystem;
    final verySlow = (pace > 3 && moreFromSystem) || _shortMb(load, machine) > nowShort + 1024;
    final KoboldContextOutcome outcome;
    if (c < kKoboldContextFloor) {
      outcome = KoboldContextOutcome.tooSmall;
    } else if (c == fit.contextSize && !overflow) {
      outcome = KoboldContextOutcome.likeNow;
    } else if (outOfMemory || verySlow) {
      outcome = KoboldContextOutcome.tooBig;
    } else if (pace < 0.92) {
      outcome = KoboldContextOutcome.faster;
    } else if (pace <= 1.08) {
      outcome = KoboldContextOutcome.likeNow;
    } else if (pace <= 1.5) {
      outcome = KoboldContextOutcome.littleSlower;
    } else {
      outcome = KoboldContextOutcome.slower;
    }
    verdicts.add(
      KoboldContextVerdict(
        contextSize: c,
        outcome: outcome,
        verySlow: verySlow,
        outOfMemory: outOfMemory,
        faster: pace < 0.92,
      ),
    );
    if (c >= kKoboldContextFloor && !outOfMemory && !verySlow && (largestGood == null || c > largestGood)) {
      largestGood = c;
    }
  }
  return (verdicts: verdicts, largestGood: largestGood);
}

double _cost(KoboldLoad l, KoboldFit fit, KoboldMachine machine, {bool systemOnly = false}) {
  const mib = 1024 * 1024;
  final info = fit.info;
  final used = info.isMoe ? (info.expertUsedCount ?? 8) / (info.expertCount ?? 8) : 1.0;
  final w = info.weights;
  final double cost;
  if (machine.unified) {
    if (systemOnly) return 0;
    final weights = w == null ? l.modelMb.toDouble() : (w.total - w.tokenEmbedding - w.experts * (1 - used)) / mib;
    cost = weights + l.cacheMb + l.ramCacheMb;
  } else {
    final embedding = (w?.tokenEmbedding ?? 0) / mib;
    final ramRest = (l.ramWeightsMb - l.ramExpertsMb - embedding).clamp(0, double.infinity);
    final card = l.modelMb + l.expertsMb * used + l.cacheMb;
    final ram = ramRest + l.ramExpertsMb * used + l.ramCacheMb;
    if (systemOnly) return 6 * ram;
    cost = card + 6 * ram;
  }
  return cost <= 0 ? 1 : cost;
}

int _shortMb(KoboldLoad l, KoboldMachine machine) =>
    machine.unified ? 0 : (l.ramWeightsMb + l.ramCacheMb - machine.systemMb).clamp(0, 1 << 30);

({String title, String text}) koboldContextWords(
  KoboldContextVerdict v, {
  required int? largestGood,
  bool isCurrent = false,
}) {
  switch (v.outcome) {
    case KoboldContextOutcome.tooSmall:
      return (
        title: 'Not recommended or supported.',
        text:
            'Below ${koboldTokens(kKoboldContextFloor)} tokens the character '
            'remembers very little of the chat. '
            '${v.faster ? 'It is a little faster here, not enough to make '
                      'up for that.' : 'It is no faster here either.'}',
      );
    case KoboldContextOutcome.likeNow:
      return (title: 'Works like now.', text: isCurrent ? 'Nothing else changes.' : 'Replies come as fast as now.');
    case KoboldContextOutcome.faster:
      return (title: 'Works, faster.', text: 'Replies come faster than now.');
    case KoboldContextOutcome.littleSlower:
      return (title: 'Works, a little slower.', text: 'Replies take a little longer than now.');
    case KoboldContextOutcome.slower:
      return (title: 'Works, slower.', text: 'Replies take noticeably longer than now.');
    case KoboldContextOutcome.tooBig:
      final why = [
        if (v.verySlow) 'Replies would be very slow',
        if (v.outOfMemory) 'the computer may run out of memory',
      ].join(', and ');
      final most = largestGood == null ? '' : ' The most that works well here is ${koboldTokens(largestGood)}.';
      return (title: 'Too big for this computer.', text: '${why[0].toUpperCase()}${why.substring(1)}.$most');
  }
}

String koboldTokens(int n) {
  final s = '$n';
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return out.toString();
}
