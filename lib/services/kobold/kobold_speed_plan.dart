// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The speed test's plan (the maintainer's ruling, 2026-10-06): which
// settings it tries, in what order, how it decides, and what it says. One
// setting at a time, each tried with the best found so far and then fixed.
// The score is a whole turn: reading 1,000 tokens and writing 200 at the
// speeds KoboldCpp printed for the timing prompt.

import 'kobold_backend_choice.dart';
import 'kobold_launch_config.dart';
import 'kobold_mmq_timing.dart';

enum KoboldKnob { batch, mmq, mmap, mlock, flashAttention }

class KoboldKnobs {
  const KoboldKnobs({
    required this.batch,
    required this.mmq,
    required this.mmap,
    required this.mlock,
    required this.flashAttention,
  });

  final int batch;
  final bool mmq;
  final bool mmap;
  final bool mlock;
  final bool flashAttention;

  Object valueOf(KoboldKnob k) => switch (k) {
    KoboldKnob.batch => batch,
    KoboldKnob.mmq => mmq,
    KoboldKnob.mmap => mmap,
    KoboldKnob.mlock => mlock,
    KoboldKnob.flashAttention => flashAttention,
  };

  KoboldKnobs withValue(KoboldKnob k, Object v) => KoboldKnobs(
    batch: k == KoboldKnob.batch ? v as int : batch,
    mmq: k == KoboldKnob.mmq ? v as bool : mmq,
    mmap: k == KoboldKnob.mmap ? v as bool : mmap,
    mlock: k == KoboldKnob.mlock ? v as bool : mlock,
    flashAttention: k == KoboldKnob.flashAttention ? v as bool : flashAttention,
  );

  @override
  bool operator ==(Object other) =>
      other is KoboldKnobs &&
      other.batch == batch &&
      other.mmq == mmq &&
      other.mmap == mmap &&
      other.mlock == mlock &&
      other.flashAttention == flashAttention;

  @override
  int get hashCode => Object.hash(batch, mmq, mmap, mlock, flashAttention);

  @override
  String toString() =>
      'batch $batch, mmq $mmq, mmap $mmap, mlock $mlock, '
      'flash attention $flashAttention';
}

class KoboldSpeedFacts {
  const KoboldSpeedFacts({
    required this.batches,
    required this.mmq,
    required this.mlock,
    required this.flashAttention,
    this.mmap = true,
  });

  final List<int> batches;

  final bool mmq;

  final bool mmap;

  final bool mlock;

  final bool flashAttention;
}

KoboldSpeedFacts koboldSpeedFactsFor({
  required KoboldBackendChoice gpu,
  required List<int> batches,
  required bool layersManual,
  required bool isMoe,
  required KvQuant kvQuant,
  required bool flashAttentionRuns,
}) => KoboldSpeedFacts(
  batches: batches,
  mmq: gpu.backend == KoboldGpuBackend.cuda,
  mlock: layersManual && !isMoe,
  flashAttention: flashAttentionRuns && !kvQuant.needsFlashAttention,
);

List<(KoboldKnob, List<Object>)> koboldSpeedSteps(KoboldSpeedFacts f) => [
  if (f.batches.length > 1) (KoboldKnob.batch, f.batches),
  if (f.mmq) (KoboldKnob.mmq, const [true, false]),
  if (f.mmap) (KoboldKnob.mmap, const [true, false]),
  if (f.mlock) (KoboldKnob.mlock, const [false, true]),
  if (f.flashAttention) (KoboldKnob.flashAttention, const [true, false]),
];

const double kKoboldSpeedBand = 0.02;

class KoboldSpeedRun {
  KoboldSpeedRun(this.start, KoboldSpeedFacts facts) : best = start, _steps = koboldSpeedSteps(facts);

  final KoboldKnobs start;
  final List<(KoboldKnob, List<Object>)> _steps;

  KoboldKnobs best;
  double? bestSeconds;

  double? startSeconds;

  final List<({KoboldKnobs knobs, double? seconds})> tried = [];

  int _step = 0;
  int _value = 0;
  final List<({KoboldKnobs knobs, double seconds})> _thisKnob = [];

  int get total =>
      1 +
      [
        for (final (knob, values) in _steps) values.where((v) => v != start.valueOf(knob)).length,
      ].fold(0, (a, b) => a + b);

  KoboldKnobs? next() {
    if (tried.isEmpty) return start;
    if (startSeconds == null) return null;
    while (_step < _steps.length) {
      final (knob, values) = _steps[_step];
      while (_value < values.length) {
        final v = values[_value];
        if (v != best.valueOf(knob)) return best.withValue(knob, v);
        _value++;
      }
      _fix();
      _step++;
      _value = 0;
    }
    return null;
  }

  void record(KoboldKnobs knobs, double? seconds) {
    tried.add((knobs: knobs, seconds: seconds));
    if (tried.length == 1) {
      startSeconds = bestSeconds = seconds;
      return;
    }
    if (seconds != null) _thisKnob.add((knobs: knobs, seconds: seconds));
    _value++;
  }

  void _fix() {
    ({KoboldKnobs knobs, double seconds})? pick;
    for (final t in _thisKnob) {
      if (t.seconds < bestSeconds! * (1 - kKoboldSpeedBand) && (pick == null || t.seconds < pick.seconds)) {
        pick = t;
      }
    }
    if (pick != null) {
      best = pick.knobs;
      bestSeconds = pick.seconds;
    }
    _thisKnob.clear();
  }

  double get gain {
    final a = startSeconds;
    final b = bestSeconds;
    if (a == null || b == null || a <= 0 || best == start) return 0;
    return 1 - b / a;
  }
}

String koboldSpeedResultWords(double gain) {
  final percent = (gain * 100).round();
  return percent < 1 ? 'Your current settings were already the fastest.' : 'Replies now come about $percent% sooner.';
}

Duration koboldGuessLoad(int bytes) => Duration(seconds: 6 + (bytes / 1e9 * 3).round());

Duration koboldGuessTiming(KoboldSpeed? last) {
  final read = last != null && koboldReadCounts(last) ? last.read / last.readSeconds : 500.0;
  final write = last != null && koboldWriteCounts(last) ? last.written / last.writeSeconds : 15.0;
  final seconds = 2100 / read + kKoboldTimingWrite / write;
  return Duration(milliseconds: (seconds * 1000).round());
}

Duration koboldSpeedLeft({required int left, required Duration perStep, required Duration load}) =>
    perStep * left + load;

String koboldAboutWords(Duration d) {
  final seconds = d.inSeconds;
  if (seconds < 45) return 'less than a minute';
  if (seconds < 90) return 'about a minute';
  return 'about ${(seconds / 60).round()} minutes';
}

String koboldSpeedAskWords(Duration takes, {String? replaces}) {
  final about = koboldAboutWords(takes);
  final time = about == 'less than a minute' ? 'This takes less than a minute.' : 'This takes $about.';
  final over = replaces == null ? '' : ' It replaces the settings saved as "$replaces".';
  return '$time Replies may start sooner afterwards.$over Run it?';
}

String koboldSpeedChatWaitWords(Duration left) => 'Testing speed settings, ${koboldAboutWords(left)} left.';
