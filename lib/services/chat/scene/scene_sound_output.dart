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
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/audio_playback.dart';

import 'scene_sound_service.dart';

class AudioplayersSceneSoundOutput implements SceneSoundOutput {
  AudioplayersSceneSoundOutput({@visibleForTesting Future<AudioPlayer?> Function()? playerFactory})
    : _newPlayer = playerFactory ?? AudioPlayback.create;

  final Future<AudioPlayer?> Function() _newPlayer;

  static const kSceneLoopSeam = Duration(milliseconds: 600);

  static const _tick = Duration(milliseconds: 50);

  final List<AudioPlayer?> _players = [null, null];
  final List<Future<AudioPlayer?>?> _making = [null, null];
  Future<AudioPlayer?>? _shot;
  int _leadAt = 0;
  AudioPlayer? _takeover;
  String? _asset;
  Duration _duration = Duration.zero;
  double _gain = 1;
  double _crossF = 0;
  int _crossMs = 0;
  bool _crossing = false;
  bool _paused = false;
  int _gen = 0;
  Timer? _watch;

  AudioPlayer? get _lead => _players[_leadAt];

  @override
  Future<void> loop(String? asset, double volume) async {
    final gen = ++_gen;
    _watch?.cancel();
    _watch = null;
    _paused = false;
    _gain = volume;
    _takeover = null;
    _crossing = false;
    _crossF = 0;
    _crossMs = 0;
    if (asset == null) {
      _asset = null;
      await _stopAll();
      return;
    }
    final lead = await _slot(0);
    if (gen != _gen) return;
    if (lead == null) return;
    _leadAt = 0;
    unawaited(_slot(1));
    _asset = asset;
    await _stopOther();
    await _quietly(lead.stop(), 'clear the lead for its new file');
    await lead.setReleaseMode(ReleaseMode.stop);
    await lead.play(_sourceFor(asset), volume: volume);
    final duration = await _durationOf(lead);
    if (gen != _gen) return;
    _duration = duration;
    if (_duration > kSceneLoopSeam * 2) {
      _watch = Timer.periodic(_tick, (_) => _onTick(gen));
    } else {
      await lead.setReleaseMode(ReleaseMode.loop);
    }
  }

  @override
  Future<void> setLoopVolume(double volume) async {
    _gain = volume;
    final lead = _lead;
    if (lead == null) return;
    await _setMix(lead);
  }

  @override
  Future<void> pauseLoop() async {
    _paused = true;
    final lead = _lead;
    final over = _takeover;
    if (lead != null) await _quietly(lead.pause(), 'pause the loop');
    if (over != null) await _quietly(over.pause(), 'pause the handover');
  }

  @override
  Future<void> resumeLoop() async {
    _paused = false;
    final lead = _lead;
    final over = _takeover;
    if (over != null) await _quietly(over.resume(), 'resume the handover');
    if (lead != null) await _quietly(lead.resume(), 'resume the loop');
  }

  @override
  Future<void> oneShot(String asset, double volume) async {
    final player = await (_shot ??= _newPlayer());
    await player?.play(AssetSource(asset), volume: volume);
  }

  @override
  Future<void> dispose() async {
    _gen++;
    _watch?.cancel();
    _watch = null;
    _takeover = null;
    for (var i = 0; i < _players.length; i++) {
      final player = _players[i];
      if (player == null) continue;
      await _quietly(player.dispose(), 'release a loop player');
    }
    _players[0] = null;
    _players[1] = null;
    final shot = await _shot;
    if (shot != null) await _quietly(shot.dispose(), 'release the shot player');
  }

  void _onTick(int gen) {
    if (_paused || gen != _gen) return;
    unawaited(_step(gen));
  }

  Future<void> _step(int gen) async {
    final lead = _lead;
    final asset = _asset;
    if (lead == null || asset == null) return;
    final over = _takeover;
    if (over == null) {
      if (_crossing) return;
      final pos = await _position(lead);
      if (gen != _gen || _paused || _lead != lead) return;
      final seamAt = _duration - kSceneLoopSeam;
      if (pos < seamAt) return;
      _crossing = true;
      unawaited(_beginCross(lead, asset, gen, (pos - seamAt).inMilliseconds));
      return;
    }
    _crossMs += _tick.inMilliseconds;
    final f = (_crossMs / kSceneLoopSeam.inMilliseconds).clamp(0.0, 1.0);
    _crossF = f;
    await _setMix(lead);
    if (gen != _gen || _lead != lead) return;
    if (f >= 1.0) {
      _takeover = null;
      _crossing = false;
      _crossMs = 0;
      _crossF = 0;
      _leadAt = 1 - _leadAt;
      await _quietly(lead.stop(), 'stop the crossed player');
      assert(identical(_lead, over));
    }
  }

  Future<void> _beginCross(AudioPlayer lead, String asset, int gen, int startMs) async {
    final over = await _slot(1 - _leadAt);
    if (gen != _gen || _paused || _lead != lead) {
      _crossing = false;
      return;
    }
    if (over == null) {
      _crossing = false;
      await _quietly(lead.seek(Duration.zero), 'rewind the loop');
      return;
    }
    _takeover = over;
    _crossMs = startMs < 0 ? 0 : startMs;
    try {
      await over.setReleaseMode(ReleaseMode.stop);
      await over.play(_sourceFor(asset), volume: 0);
    } catch (e) {
      if (_takeover == over) {
        _takeover = null;
        _crossing = false;
      }
      await _quietly(lead.seek(Duration.zero), 'rewind the loop after a failed handover');
      debugPrint('SceneSound: loop handover failed, riding the native seek: $e');
    }
  }

  Future<void> _setMix(AudioPlayer lead) async {
    final over = _takeover;
    if (over == null) {
      await _quietly(lead.setVolume(_gain), 'set the loop volume');
      return;
    }
    final angle = _crossF * math.pi / 2;
    await _quietly(lead.setVolume(_gain * math.cos(angle)), 'fade the loop out across the seam');
    await _quietly(over.setVolume(_gain * math.sin(angle)), 'fade the handover in across the seam');
  }

  Future<AudioPlayer?> _slot(int i) async {
    final made = await (_making[i] ??= _newPlayer());
    if (made != null) {
      _players[i] = made;
      return made;
    }
    if (_making[i] != null) _making[i] = null;
    return _players[i];
  }

  Future<void> _stopOther() async {
    final other = _players[1 - _leadAt];
    if (other == null) return;
    try {
      await other.stop();
    } catch (e, st) {
      debugPrint('SceneSound: could not stop the idle player: $e\n$st');
      rethrow;
    }
  }

  Future<void> _stopAll() async {
    for (final player in _players) {
      if (player == null) continue;
      try {
        await player.stop();
      } catch (e, st) {
        debugPrint('SceneSound: could not stop a loop player: $e\n$st');
        rethrow;
      }
    }
  }

  Future<Duration> _position(AudioPlayer player) async {
    try {
      return await player.getCurrentPosition() ?? Duration.zero;
    } catch (_) {
      return Duration.zero;
    }
  }

  Future<Duration> _durationOf(AudioPlayer player) async {
    try {
      final d = await player.getDuration();
      if (d != null && d > Duration.zero) return d;
    } catch (_) { /* no-op */ }
    try {
      return await player.onDurationChanged.firstWhere((d) => d > Duration.zero).timeout(const Duration(seconds: 2));
    } catch (_) {
      return Duration.zero;
    }
  }

  Future<void> _quietly(Future<void> op, String what) async {
    try {
      await op;
    } catch (e, st) {
      debugPrint('SceneSound: could not $what: $e\n$st');
    }
  }

  static Source _sourceFor(String path) => path.startsWith('audio/')
      ? AssetSource(path)
      : (path.startsWith('http://') || path.startsWith('https://') ? UrlSource(path) : DeviceFileSource(path));
}
