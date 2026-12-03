// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/foundation.dart';

const kComfyUpCheckEvery = Duration(seconds: 20);

class ComfyBackoff {
  ComfyBackoff({
    required this.attempt,
    this.first = const Duration(seconds: 2),
    this.most = const Duration(seconds: 30),
  });

  final Future<bool> Function() attempt;
  final Duration first;
  final Duration most;

  Timer? _timer;
  Duration _wait = Duration.zero;
  int _run = 0;
  bool _trying = false;

  bool _startAfterTry = false;

  bool get active => _timer != null || _trying;

  @visibleForTesting
  Duration get nextWait => _wait;

  void start() {
    if (_timer != null) return;
    if (_trying) {
      _startAfterTry = true;
      return;
    }
    _wait = first;
    _schedule(_run);
  }

  void stop() {
    _run++;
    _startAfterTry = false;
    _timer?.cancel();
    _timer = null;
  }

  void _schedule(int run) {
    _timer = Timer(_wait, () => _tick(run));
  }

  Future<void> _tick(int run) async {
    _timer = null;
    _trying = true;
    var up = false;
    try {
      up = await attempt();
    } catch (e) {
      debugPrint('ComfyUI: looking for the server failed: $e');
    } finally {
      _trying = false;
    }
    if (_startAfterTry) {
      _startAfterTry = false;
      _wait = first;
      _schedule(_run);
      return;
    }
    if (up || run != _run) return;
    final doubled = _wait * 2;
    _wait = doubled > most ? most : doubled;
    _schedule(run);
  }
}
