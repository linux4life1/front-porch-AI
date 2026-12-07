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
import 'package:flutter/material.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/story_narration_service.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';

Future<void> showVoiceOffDialog(BuildContext context) {
  return showWarmDialog<void>(
    context,
    title: 'Voice is off',
    icon: Icons.volume_off_outlined,
    content: const Text(
      'Reading aloud needs the voice engine. Turn it on under '
      'Settings → Voice & Media → Text-to-Speech, then tap Read to me '
      'again.',
    ),
    actions: [warmDialogCancel(context, label: 'OK')],
  );
}

class StoryReadAlong {
  bool isReading = false;
  int bufferedPageCount = 0;

  AudioPlayer? _player;

  Future<File?> _generatePageAudio(String pageText, TtsService tts, List<StoryCastMember> cast) {
    return StoryNarrationService.synthesizeStitchedWav(pageText, cast, tts, isCancelled: () => !isReading);
  }

  Future<void> run({
    required TtsService tts,
    required List<StoryCastMember> cast,
    required int flipCount,
    required int Function() currentPage,
    required String Function(int flipPage) pageText,
    required VoidCallback advancePage,
    required bool Function() isMounted,
    required void Function(VoidCallback fn) update,
  }) async {
    const bufferDepth = 3; // How many pages ahead to pre-generate

    final Map<int, File?> audioBuffer = {};
    bufferedPageCount = 0;

    int nextPageToBuffer = currentPage();
    bool bufferDone = false;

    Future<void> fillBuffer() async {
      while (isReading && !bufferDone) {
        if (nextPageToBuffer >= flipCount) {
          bufferDone = true;
          break;
        }
        if (nextPageToBuffer - currentPage() >= bufferDepth) {
          await Future.delayed(const Duration(milliseconds: 200));
          continue;
        }
        final pageIdx = nextPageToBuffer;
        nextPageToBuffer++;

        final text = pageText(pageIdx);
        if (text.trim().isEmpty) {
          audioBuffer[pageIdx] = null;
          continue;
        }

        final file = await _generatePageAudio(text, tts, cast);
        if (!isReading) break;
        audioBuffer[pageIdx] = file;
        if (isMounted()) {
          update(() {
            bufferedPageCount = audioBuffer.length - 1; // -1 for the page currently playing
          });
        }
      }
    }

    final bufferFuture = fillBuffer();

    while (!audioBuffer.containsKey(currentPage()) && isReading) {
      await Future.delayed(const Duration(milliseconds: 100));
    }

    while (isReading && currentPage() < flipCount) {
      if (!audioBuffer.containsKey(currentPage())) {
        while (!audioBuffer.containsKey(currentPage()) && isReading) {
          await Future.delayed(const Duration(milliseconds: 100));
        }
        continue;
      }

      final audioFile = audioBuffer[currentPage()];
      if (audioFile != null && audioFile.existsSync() /* io-ok: read-aloud loop, not build */ ) {
        final segPlayer = await AudioPlayback.create();
        if (segPlayer == null) break;
        _player = segPlayer;
        final completer = Completer<void>();
        final sub = segPlayer.onPlayerComplete.listen((_) {
          if (!completer.isCompleted) completer.complete();
        });
        final stopSub = segPlayer.onPlayerStateChanged.listen((state) {
          if (state == PlayerState.stopped && !completer.isCompleted) {
            completer.complete();
          }
        });

        try {
          await segPlayer.play(DeviceFileSource(audioFile.path));
          await completer.future;
        } catch (e) {
          debugPrint('[ReadAlong] Playback error: $e');
        } finally {
          await sub.cancel();
          await stopSub.cancel();
          if (_player == segPlayer) _player = null;
          await segPlayer.dispose();
        }
      }

      if (!isReading) break;

      audioBuffer.remove(currentPage());
      if (isMounted()) {
        update(() {
          bufferedPageCount = audioBuffer.length;
        });
      }

      if (currentPage() < flipCount - 1) {
        advancePage();
        await Future.delayed(const Duration(milliseconds: 800));
      } else {
        break; // End of story
      }
    }

    bufferDone = true;
    await bufferFuture; // Clean up the buffer filler

    _player?.stop();
    if (isMounted()) update(() => isReading = false);
  }

  void stop() {
    isReading = false;
    _player?.stop();
  }

  void dispose() {
    _player?.dispose();
  }
}
