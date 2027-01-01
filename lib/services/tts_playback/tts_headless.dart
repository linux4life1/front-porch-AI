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

import 'package:front_porch_ai/services/kokoro_engine.dart';
import 'package:front_porch_ai/utils/utils.dart';

import 'speech_render.dart';
import 'tts_context.dart';
import 'tts_text.dart';

class TtsHeadlessGenerator {
  TtsHeadlessGenerator(this._c);

  final TtsContext _c;

  Future<File?> generateAudioFile(String text, {String? voiceKey}) async {
    if (!_c.storage.ttsSettings.ttsEnabled) return null;

    final epoch = _c.state.epoch;
    bool current() => _c.state.epoch == epoch;
    // A hosted request carries its own warning in the audio response.
    var voice = _c.playbackVoice(voiceKey, notify: false);
    if (voice.isEmpty) return null;

    if (_c.isPiperEngine && !await _c.voiceManager.isVoiceInstalled(voice)) {
      print('TTS WARNING (generateAudioFile): Character voice "$voice" not found for Piper. Falling back.');
      voice = _c.playbackVoice(null);
      if (voice.isEmpty) return null;
    }

    if (!current()) return null;
    final plan = await _c.director().prepare(text, current: current);
    if (!current()) return null;
    final sanitized = plan.spoken;
    if (sanitized.trim().isEmpty) return null;

    if (_c.isPiperEngine && !await _c.ensurePiperVoice(voice)) return null;

    final wavFiles = <File>[];
    try {
      if (_c.storage.ttsSettings.ttsEngine == 'kokoro') {
        final ready = await _c.activeEngine.ensureModelReady(onProgress: (_) {});
        if (!ready) return null;

        if (_c.activeEngine is KokoroEngine) {
          unawaited((_c.activeEngine as KokoroEngine).ensureWorkersWarm());
        }
      }

      if (!current()) return null;
      final sentences = plan.requests;

      if (_c.storage.ttsSettings.ttsEngine == 'elevenlabs') {
        final engine = _c.activeEngine;
        final speed = _c.storage.ttsSettings.ttsSpeechRate;
        final wav = await engine.generateAudio(sanitized, voice, speed);
        if (wav != null) wavFiles.add(wav);
      } else if (_c.isPiperEngine) {
        final speed = _c.storage.ttsSettings.ttsSpeechRate;
        for (int i = 0; current() && i < sentences.length; i++) {
          final wav = await _c.piperGenerateWav(voice, sentences[i].text, i, speed);
          if (wav == null) {
            cleanupTtsFiles(wavFiles);
            return null;
          }
          wavFiles.add(wav);
        }
      } else {
        final engine = _c.activeEngine;
        final speed = _c.storage.ttsSettings.ttsSpeechRate;
        final maxConcurrency = _c.storage.ttsSettings.ttsConcurrency;

        for (int batchStart = 0; current() && batchStart < sentences.length; batchStart += maxConcurrency) {
          final batchEnd = (batchStart + maxConcurrency).clamp(0, sentences.length);
          final futures = <Future<File?>>[];
          for (int i = batchStart; i < batchEnd; i++) {
            futures.add(renderLine(engine, sentences[i], voice, speed));
          }
          final results = await Future.wait(
            futures,
            cleanUp: (file) {
              if (file != null) cleanupTtsFiles([file]);
            },
          );
          wavFiles.addAll(results.whereType<File>());
          if (results.contains(null)) {
            cleanupTtsFiles(wavFiles);
            return null;
          }
        }
      }

      if (!current()) {
        cleanupTtsFiles(wavFiles);
        return null;
      }
      if (wavFiles.isEmpty) return null;

      if (wavFiles.length == 1) return wavFiles.first;

      final combinedWav = await WavUtils.concatenateWavFiles(wavFiles);
      cleanupTtsFiles(wavFiles);
      if (!current() && combinedWav != null) {
        cleanupTtsFiles([combinedWav]);
        return null;
      }
      return combinedWav;
    } catch (e) {
      cleanupTtsFiles(wavFiles);
      print('TTS generateAudioFile error: $e');
      return null;
    }
  }
}
