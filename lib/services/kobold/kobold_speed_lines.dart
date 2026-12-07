// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the speed test reads from the engine: the speed line KoboldCpp
// prints after each request, once per request, and how long a load of each
// model took, for the time it says is left.

import 'dart:async';

import 'kobold_mmq_timing.dart';

class KoboldSpeedLines {
  String _pending = '';

  KoboldSpeed? _pendingCounted;
  int _seen = 0;
  final List<(int, KoboldSpeed)> _recent = [];
  final List<(int, Completer<KoboldSpeed?>)> _waiting = [];

  int get seen => _seen;

  KoboldSpeed? get last => _recent.isEmpty ? null : _recent.last.$2;

  void add(String chunk) {
    final hadPending = _pending.isNotEmpty;
    final lines = (_pending + chunk).split(RegExp(r'\r\n|\r|\n'));
    var pending = lines.removeLast();
    for (var i = 0; i < lines.length; i++) {
      final speed = parseKoboldSpeed(lines[i]);
      if (speed == null) continue;
      if (i == 0 && hadPending && speed == _pendingCounted) continue;
      _count(speed);
    }
    if (lines.isNotEmpty) _pendingCounted = null;
    if (pending.length > 4096) {
      pending = pending.substring(pending.length - 4096);
    }
    _pending = pending;
    final now = parseKoboldSpeed(pending);
    if (now != null && now != _pendingCounted) {
      _pendingCounted = now;
      _count(now);
    }
  }

  void _count(KoboldSpeed speed) {
    _seen++;
    _recent.add((_seen, speed));
    if (_recent.length > 8) _recent.removeAt(0);
    for (final w in _waiting.toList()) {
      if (_seen > w.$1) {
        _waiting.remove(w);
        w.$2.complete(speed);
      }
    }
  }

  Future<KoboldSpeed?> after(int mark, {Duration timeout = const Duration(seconds: 30)}) {
    for (final (n, speed) in _recent) {
      if (n > mark) return Future.value(speed);
    }
    final waiter = (mark, Completer<KoboldSpeed?>());
    _waiting.add(waiter);
    return waiter.$2.future.timeout(
      timeout,
      onTimeout: () {
        _waiting.remove(waiter);
        return null;
      },
    );
  }
}

class KoboldLoadClock {
  final Stopwatch _clock = Stopwatch()..start();
  Duration? _started;
  final Map<String, Duration> _took = {};

  void started() => _started = _clock.elapsed;

  void ready(String? model) {
    final began = _started;
    _started = null;
    if (began == null || model == null || model.isEmpty) return;
    _took[model] = _clock.elapsed - began;
  }

  Duration? lastFor(String model) => _took[model];
}
