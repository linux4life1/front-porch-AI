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
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/services/audio_playback.dart';

class TtsWavPlayer {
  TtsWavPlayer({this.onUnavailable});

  final VoidCallback? onUnavailable;

  Future<AudioPlayer?>? _audioPlayer;
  Process? _afplayProcess; // macOS audio playback process

  Future<AudioPlayer?> _player() => _audioPlayer ??= AudioPlayback.create();

  Future<void> play(File wavFile) async {
    if (Platform.isMacOS) {
      try {
        _afplayProcess = await Process.start('afplay', [wavFile.path]);
        final exitCode = await _afplayProcess!.exitCode;
        _afplayProcess = null;
        if (exitCode != 0) {
          print('afplay exited with code $exitCode');
        }
      } catch (e) {
        _afplayProcess = null;
        print('afplay failed: $e');
      }
    } else {
      final player = await _player();
      if (player == null) {
        onUnavailable?.call();
        return;
      }
      final completer = Completer<void>();
      void finish() {
        if (!completer.isCompleted) completer.complete();
      }

      final sub = player.onPlayerComplete.listen((_) => finish());
      final stopSub = player.onPlayerStateChanged.listen((state) {
        if (state == PlayerState.stopped) finish();
      });

      try {
        await player.play(DeviceFileSource(wavFile.path));
        await completer.future;
      } finally {
        await sub.cancel();
        await stopSub.cancel();
      }
    }
  }

  Future<void> stop() async {
    _afplayProcess?.kill();
    _afplayProcess = null;
    await (await _audioPlayer)?.stop();
  }

  void dispose() => _audioPlayer?.then((p) => p?.dispose());
}
