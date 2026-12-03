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

import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path/path.dart' as p;

import 'scene_effects_sim.dart';
import 'scene_sound.dart';
import 'scene_tokens.dart';

abstract interface class SceneSoundOutput {
  Future<void> loop(String? asset, double volume);

  Future<void> setLoopVolume(double volume);

  Future<void> pauseLoop();
  Future<void> resumeLoop();

  Future<void> oneShot(String asset, double volume);

  Future<void> dispose();
}

typedef SceneSoundTimer = Timer Function(Duration after, void Function() run);

typedef SceneSoundTicker = Timer Function(Duration every, void Function(Timer timer) tick);

class _SceneSoundChannel {
  _SceneSoundChannel(this.makeOutput, this.ticker, this.audioRootPath);

  final SceneSoundOutput Function() makeOutput;
  final SceneSoundTicker ticker;
  final String? audioRootPath;

  void Function()? onSettled;
  SceneSoundOutput? _out;

  SceneSoundSource? current;
  double gain = 0;
  bool paused = false;
  bool switching = false;
  Timer? ramp;
  SceneLoop? failedLoop;
  SceneSoundSource? failed;
  bool disposed = false;

  SceneSoundOutput output() => _out ??= makeOutput();

  void _guard(Future<void> f, String what) {
    unawaited(
      f.catchError((Object e, StackTrace st) {
        debugPrint('SceneSound: could not $what: $e\n$st');
      }),
    );
  }

  void reconcile({required SceneSoundSource? want, required double target, required bool visible}) {
    if (disposed || switching) return;
    final asked = want;
    final ask = asked == failed ? null : asked;
    if (!visible) {
      if (ask == null && current != null) {
        unawaited(swap(null));
      } else {
        hold();
      }
      return;
    }
    if (paused && ask == current) {
      paused = false;
      _guard(output().resumeLoop(), 'resume the loop');
    }
    if (ask != current) {
      paused = false;
      if (current == null || gain <= 0) {
        unawaited(swap(ask));
      } else {
        rampTo(0, then: () => unawaited(swap(ask)));
      }
      return;
    }
    if (current != null) rampTo(target);
  }

  void hold() {
    ramp?.cancel();
    ramp = null;
    if (current == null || paused) return;
    paused = true;
    setGain(0);
    _guard(output().pauseLoop(), 'pause the loop');
  }

  Future<void> swap(SceneSoundSource? next) async {
    ramp?.cancel();
    ramp = null;
    switching = true;
    var started = next;
    try {
      await output().loop(next == null ? null : _pathFor(next), 0);
    } catch (e, st) {
      debugPrint(
        'SceneSound: could not start ${next?.file ?? 'silence'}: '
        '$e\n$st',
      );
      if (next != null) {
        failed = next;
        failedLoop = next.bundledLoop;
        started = null;
      }
    }
    current = started;
    gain = 0;
    paused = false;
    switching = false;
    onSettled?.call();
  }

  void rampTo(double to, {void Function()? then}) {
    ramp?.cancel();
    ramp = null;
    final from = gain;
    final length = sceneRampLength(from, to);
    if (length < kSceneRampStep) {
      if (from != to) setGain(to);
      then?.call();
      return;
    }
    var elapsed = Duration.zero;
    ramp = ticker(kSceneRampStep, (timer) {
      elapsed += kSceneRampStep;
      setGain(sceneRampAt(from: from, to: to, elapsed: elapsed));
      if (elapsed >= length) {
        timer.cancel();
        if (identical(ramp, timer)) ramp = null;
        then?.call();
      }
    });
  }

  void setGain(double value) {
    gain = value;
    _guard(output().setLoopVolume(value), 'set the loop volume');
  }

  String? _pathFor(SceneSoundSource? source) {
    if (source == null) return null;
    if (source.kind == SceneSoundSourceKind.device && audioRootPath != null && audioRootPath!.isNotEmpty) {
      return p.join(audioRootPath!, 'audio', source.file);
    }
    return sceneSoundSourcePath(source);
  }

  Future<void> dispose() async {
    if (disposed) return;
    disposed = true;
    ramp?.cancel();
    ramp = null;
    final out = _out;
    _out = null;
    if (out == null) return;
    try {
      await out.dispose();
    } catch (e, st) {
      debugPrint('SceneSound: could not release the players: $e\n$st');
    }
  }
}

class SceneSoundService {
  SceneSoundService({
    required SceneSoundOutput Function() output,
    SceneSoundOutput Function()? overlayOutput,
    SceneSoundTimer? timer,
    SceneSoundTicker? ticker,
    String? audioRootPath,
  }) : _timer = timer ?? Timer.new,
       _base = _SceneSoundChannel(output, ticker ?? Timer.periodic, audioRootPath),
       _overlay = overlayOutput == null
           ? null
           : _SceneSoundChannel(overlayOutput, ticker ?? Timer.periodic, audioRootPath) {
    _base.onSettled = _reconcile;
    _overlay?.onSettled = _reconcile;
  }

  final SceneSoundTimer _timer;
  final _SceneSoundChannel _base;

  final _SceneSoundChannel? _overlay;

  SceneTokens? _tokens;
  bool _enabled = false;
  double _volume = 0.5;
  bool _speaking = false;
  bool _visible = true;
  bool _disposed = false;
  final Set<Timer> _thunders = {};

  SceneLoop? get failed => _base.failedLoop ?? _overlay?.failedLoop;

  SceneLoop? get playing => _base.current?.bundledLoop;

  double get gain => _base.gain;

  bool get paused => _base.paused;

  SceneLoop? get wanted {
    final t = _tokens;
    if (!_enabled || t == null) return null;
    final src = t.base;
    if (src != null) return src.bundledLoop;
    return sceneLoopFor(condition: t.condition, daypart: t.daypart);
  }

  double get target => sceneLoopGain(volume: _volume, speaking: _speaking, visible: _visible);

  void update({required SceneTokens? tokens, required bool enabled, required double volume}) {
    _tokens = tokens;
    _enabled = enabled;
    _volume = volume;
    if (!_thunderAllowed) _cancelThunder();
    _reconcile();
  }

  set speaking(bool value) {
    if (_speaking == value) return;
    _speaking = value;
    _reconcile();
  }

  set visible(bool value) {
    if (_visible == value) return;
    _visible = value;
    if (!value) _cancelThunder();
    _reconcile();
  }

  void onFlash(SceneFlash flash) {
    if (!_thunderAllowed) return;
    late final Timer t;
    t = _timer(thunderDelayFor(flash.rumbleDelay), () {
      _thunders.remove(t);
      if (!_thunderAllowed) return;
      final volume = sceneLoopGain(volume: _volume, speaking: _speaking);
      _guard(_base.output().oneShot(sceneSoundAsset(thunderFor(flash.rumbleDelay)), volume), 'play thunder');
    });
    _thunders.add(t);
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _cancelThunder();
    await _base.dispose();
    await _overlay?.dispose();
  }

  bool get _thunderAllowed => !_disposed && _enabled && _visible && _tokens?.condition == 'storm';

  void _cancelThunder() {
    for (final t in _thunders) {
      t.cancel();
    }
    _thunders.clear();
  }

  void _guard(Future<void> f, String what) {
    unawaited(
      f.catchError((Object e, StackTrace st) {
        debugPrint('SceneSound: could not $what: $e\n$st');
      }),
    );
  }

  SceneSoundSource? get _wantedBase {
    final t = _tokens;
    if (!_enabled || t == null) return null;
    final src = t.base;
    if (src != null) return src;
    final fallback = sceneLoopFor(condition: t.condition, daypart: t.daypart);
    return fallback == null ? null : SceneSoundSource.bundled(fallback.file);
  }

  SceneSoundSource? get _wantedOverlay {
    final t = _tokens;
    if (!_enabled || t == null || _overlay == null) return null;
    return t.overlay;
  }

  void _reconcile() {
    if (_disposed) return;
    _base.reconcile(want: _wantedBase, target: target, visible: _visible);
    _overlay?.reconcile(want: _wantedOverlay, target: target, visible: _visible);
  }
}
