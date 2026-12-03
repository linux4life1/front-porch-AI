// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The speed test the Local model card runs when asked ("Find the fastest
// settings for this computer", the maintainer's ruling, 2026-10-06), and the
// one timing loop it shares with the preset editor's timing buttons. Each
// try is a reload of the staged config and one timing prompt; the engine's
// own speed line is the measure. Nothing runs unless the user asks.

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/kobold/kobold.dart';
import 'package:front_porch_ai/services/kobold_service.dart';

const String kSpeedTrialConfig = '${kStagedConfigPrefix}speed.kcpps';

Future<KoboldSpeedRun> koboldTimeSettings({
  required KoboldKnobs start,
  required KoboldSpeedFacts facts,
  required Future<Map<String, dynamic>> Function(KoboldKnobs knobs) mapFor,
  required Future<bool> Function(Map<String, dynamic> config) load,
  required Future<KoboldSpeed?> Function(int round) time,
  bool Function()? stop,
  void Function(KoboldSpeedRun run, KoboldKnobs next)? onTry,
  void Function(KoboldSpeedRun run, Duration took)? onTimed,
}) async {
  final run = KoboldSpeedRun(start, facts);
  for (var k = run.next(); k != null; k = run.next()) {
    if (stop?.call() ?? false) break;
    onTry?.call(run, k);
    final watch = Stopwatch()..start();
    final speed = await load(await mapFor(k)) ? await time(run.tried.length + 1) : null;
    run.record(k, speed == null ? null : koboldTurnSecondsOf(speed));
    onTimed?.call(run, watch.elapsed);
  }
  return run;
}

enum KoboldSpeedPhase { idle, running, stopping, done, stopped, failed }

class KoboldSpeedSetup {
  const KoboldSpeedSetup({
    required this.model,
    required this.card,
    required this.backend,
    required this.engine,
    required this.start,
    required this.facts,
    required this.load,
    required this.timing,
  });

  final String model;
  final String card;
  final String backend;
  final String? engine;
  final KoboldKnobs start;
  final KoboldSpeedFacts facts;

  final Duration load;
  final Duration timing;

  Duration get takes {
    final steps = KoboldSpeedRun(start, facts).total;
    return timing * steps + load * steps;
  }
}

class KoboldSpeedTest extends ChangeNotifier {
  KoboldSpeedTest({
    required this.kobold,
    required this.why,
    required this.setup,
    required this.mapFor,
    required this.loadTrial,
    required this.reloadChat,
    required this.save,
    required this.replaces,
  });

  final KoboldService kobold;

  final Future<String?> Function() why;
  final Future<KoboldSpeedSetup?> Function() setup;

  final Future<Map<String, dynamic>> Function(KoboldKnobs knobs) mapFor;
  final Future<bool> Function(String name, Map<String, dynamic> config) loadTrial;
  final Future<KoboldLaunchResult?> Function() reloadChat;

  final Future<void> Function(KoboldSpeedSetup s, KoboldKnobs best) save;

  final Future<String?> Function(KoboldSpeedSetup s) replaces;

  KoboldSpeedPhase phase = KoboldSpeedPhase.idle;
  int step = 0;
  int steps = 0;
  Duration left = Duration.zero;

  String doing = '';

  String? _line;
  String? _lineModel;
  bool _stop = false;

  bool get running => phase == KoboldSpeedPhase.running || phase == KoboldSpeedPhase.stopping;

  String? get line => _line;

  String? lineFor(String model) => _lineModel == model ? _line : null;

  Future<({String? ask, String? refusal})> ask() async {
    if (running) return (ask: null, refusal: 'The speed test is running.');
    final no = await why();
    if (no != null) return (ask: null, refusal: no);
    final s = await setup();
    if (s == null) {
      return (ask: null, refusal: 'The model file or this computer could not be read.');
    }
    return (ask: koboldSpeedAskWords(s.takes, replaces: await replaces(s)), refusal: null);
  }

  String? get chatRefusal => running ? koboldSpeedChatWaitWords(left) : null;

  void _notify() {
    if (hasListeners) notifyListeners();
  }

  void cancel() {
    if (phase != KoboldSpeedPhase.running) return;
    _stop = true;
    phase = KoboldSpeedPhase.stopping;
    doing = 'Stopping after this step…';
    _notify();
  }

  Future<String?> start() async {
    if (running) return 'The speed test is already running.';
    final no = await why();
    if (no != null) return no;
    _stop = false;
    phase = KoboldSpeedPhase.running;
    step = 0;
    steps = 0;
    doing = 'Waiting for KoboldCpp to finish what it is doing…';
    _notify();
    unawaited(_run());
    return null;
  }

  Future<void> _run() async {
    void Function()? letChatGo;
    KoboldSpeedSetup? s;
    var saved = false;
    try {
      letChatGo = await kobold.holdForSpeedTest();
      s = await setup();
      if (s == null) {
        throw const _Stopped('this computer or the model could not be read');
      }
      final ready = s;
      steps = KoboldSpeedRun(ready.start, ready.facts).total;
      var perStep = ready.load + ready.timing;
      left = ready.takes;
      final took = <Duration>[];
      final run = await koboldTimeSettings(
        start: ready.start,
        facts: ready.facts,
        mapFor: mapFor,
        load: (config) => loadTrial(kSpeedTrialConfig, config),
        time: kobold.timeTurn,
        stop: () => _stop,
        onTry: (run, _) {
          step = run.tried.length + 1;
          if (!_stop) {
            doing = step == 1
                ? 'Timing how fast replies come now…'
                : 'Loading the model with other settings, then timing it…';
          }
          _notify();
        },
        onTimed: (run, d) {
          if (run.tried.length > 1) took.add(d);
          if (took.isNotEmpty) {
            perStep = took.fold(Duration.zero, (a, b) => a + b) ~/ took.length;
          }
          left = koboldSpeedLeft(left: steps - run.tried.length, perStep: perStep, load: ready.load);
          _notify();
        },
      );
      if (_stop) throw const _Stopped(null);
      if (run.startSeconds == null) {
        throw const _Stopped('KoboldCpp did not say how fast it was');
      }
      doing = 'Putting the fastest settings in place…';
      _notify();
      await save(ready, run.best);
      saved = true;
      final refused = (await reloadChat())?.refusal;
      if (refused != null) {
        debugPrint('[Speed test] saved; chat was not reloaded: $refused');
        return _end(KoboldSpeedPhase.failed, _savedNotReloaded, s.model);
      }
      _end(KoboldSpeedPhase.done, koboldSpeedResultWords(run.gain), s.model);
    } on _Stopped catch (e) {
      await _putBack();
      _end(
        e.why == null ? KoboldSpeedPhase.stopped : KoboldSpeedPhase.failed,
        e.why == null
            ? 'Stopped. Your settings were not changed.'
            : 'The speed test stopped: ${e.why}. Your settings were not '
                  'changed.',
        s?.model,
      );
    } on Object catch (e) {
      debugPrint('[Speed test] stopped: $e');
      if (saved) {
        return _end(KoboldSpeedPhase.failed, _savedNotReloaded, s?.model);
      }
      await _putBack();
      _end(
        KoboldSpeedPhase.failed,
        'The speed test stopped before it finished. Your settings were not '
        'changed.',
        s?.model,
      );
    } finally {
      letChatGo?.call();
      _notify();
    }
  }

  Future<void> _putBack() async {
    doing = 'Putting your model back…';
    _notify();
    try {
      await reloadChat();
    } on Object catch (e) {
      debugPrint('[Speed test] the model could not be put back: $e');
    }
  }

  void _end(KoboldSpeedPhase p, String words, String? model) {
    phase = p;
    _line = words;
    _lineModel = model;
    doing = '';
    left = Duration.zero;
  }

  Map<String, dynamic> toJson({String? model}) => {
    'state': phase.name,
    'step': step,
    'steps': steps,
    'left': running ? koboldAboutWords(left) : null,
    'doing': doing,
    'line': model == null ? _line : lineFor(model),
  };
}

const String _savedNotReloaded =
    'Saved. The model could not be reloaded with the new settings; restart '
    'it to use them.';

class _Stopped implements Exception {
  const _Stopped(this.why);
  final String? why;
}
