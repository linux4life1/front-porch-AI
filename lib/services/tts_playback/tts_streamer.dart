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

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/services/elevenlabs_tts_engine.dart';
import 'package:front_porch_ai/services/kokoro_engine.dart';

import 'speech_render.dart';
import 'tts_context.dart';
import 'tts_text.dart';

class TtsStreamer {
  TtsStreamer(this._c);

  final TtsContext _c;

  Future<void> speakStreaming(Stream<String> sentenceStream, {String? voiceKey}) async {
    if (!_c.storage.ttsSettings.ttsEnabled) return;

    final stopping = _c.stop();
    final epoch = _c.state.epoch;
    await stopping;
    if (epoch != _c.state.epoch) return;
    bool current() => epoch == _c.state.epoch && _c.state.isSpeaking;
    final director = _c.director();
    _c.state.isSpeaking = true;
    _c.state.isGenerating = true;
    _c.state.notify();
    void bail() {
      if (!current()) return;
      _c.state.isSpeaking = false;
      _c.state.isGenerating = false;
      _c.state.notify();
    }

    var voice = _c.playbackVoice(voiceKey);
    if (voice.isEmpty) {
      print('TTS streaming: no voice configured');
      _c.state.lastError = 'Pick a voice in Settings → Text-to-Speech first.';
      _c.state.notify();
      bail();
      return;
    }

    if (_c.isPiperEngine && !await _c.voiceManager.isVoiceInstalled(voice)) {
      print('TTS WARNING (streaming): Character voice "$voice" not found for Piper. Falling back.');
      voice = _c.playbackVoice(null);
      if (voice.isEmpty) {
        bail();
        return;
      }
    }

    if (_c.isPiperEngine && !await _c.ensurePiperVoice(voice)) {
      bail();
      return;
    }

    if (_c.storage.ttsSettings.ttsEngine == 'kokoro') {
      final ready = await _c.activeEngine.ensureModelReady(
        onProgress: (p) {
          _c.state.modelDownloadProgress = p;
          _c.state.isDownloadingModel = p < 1.0;
          _c.state.notify();
        },
      );
      _c.state.isDownloadingModel = false;
      if (!ready) {
        bail();
        return;
      }

      if (_c.activeEngine is KokoroEngine) {
        unawaited((_c.activeEngine as KokoroEngine).ensureWorkersWarm());
      }
    }

    if (!current()) return;
    _c.cache.clear(); // no caching for streaming

    final engine = _c.activeEngine;
    final speed = _c.storage.ttsSettings.ttsSpeechRate;
    final tempFiles = <File>[];

    final audioQueue = <(File, String)>[];
    bool producerDone = false;
    int bufferTarget = _c.storage.sttSettings.callBufferSentences.clamp(1, 10);

    try {
      var maxConcurrency = _c.isPiperEngine ? 1 : _c.storage.ttsSettings.ttsConcurrency.clamp(1, 8);
      if (_c.storage.ttsSettings.ttsEngine == 'elevenlabs') {
        maxConcurrency = 1;
      }

      final orderedFutures = <Future<File?>>[];
      final sentenceTexts = <String>[]; // index-aligned with orderedFutures
      final completedFiles = <int, File?>{};
      int nextToQueue = 0;
      Completer<void>? futureReady; // signals when a new future completes

      final producerFuture = () async {
        try {
          await for (final sentence in director.passages(sentenceStream)) {
            if (!current()) break;

            final plan = await director.preparePassage(sentence, current: current);
            if (!current()) break;
            for (final line in plan.streamRequests) {
              if (!current()) break;
              final sanitized = line.text;
              if (sanitized.trim().isEmpty) continue;

              final idx = orderedFutures.length;
              sentenceTexts.add(sanitized);
              debugPrint('TTS streaming[$idx]: launching "$sanitized"');

              final future = () async {
                File? wavFile;
                try {
                  if (_c.isPiperEngine) {
                    wavFile = await _c.piperGenerateWav(voice, sanitized, idx, speed);
                  } else {
                    debugPrint('[TtsService] Streaming: generating audio for chunk (len=${sanitized.length})');
                    wavFile = await renderLine(engine, line, voice, speed);
                  }
                } on ElevenLabsApiException catch (e) {
                  print('TTS ElevenLabs streaming error: $e');
                  if (current()) _c.state.lastError = e.message;
                  wavFile = null;
                } catch (e) {
                  print('TTS streaming generation error: $e');
                  wavFile = null;
                }
                return wavFile;
              }();

              orderedFutures.add(future);

              future.then((file) {
                completedFiles[idx] = file;
                if (file != null) tempFiles.add(file);
                if (futureReady != null && !futureReady.isCompleted) {
                  futureReady.complete();
                }
              });

              if (orderedFutures.length >= maxConcurrency) {
                await orderedFutures[orderedFutures.length - maxConcurrency];
              }
            }
          }
        } catch (error) {
          debugPrint('TTS input stopped (${error.runtimeType})');
        } finally {
          // A finished input stream may still have directed lines rendering.
          // Drain them before declaring completion or deleting generated files.
          await Future.wait(orderedFutures);
          producerDone = true;
          if (futureReady != null && !futureReady.isCompleted) {
            futureReady.complete();
          }
        }
      }();

      void collectReady() {
        while (completedFiles.containsKey(nextToQueue)) {
          final file = completedFiles[nextToQueue];
          if (file != null) {
            audioQueue.add((file, sentenceTexts[nextToQueue]));
          }
          nextToQueue++;
        }
      }

      while (!producerDone && audioQueue.length < bufferTarget && current()) {
        futureReady = Completer<void>();
        await futureReady.future;
        collectReady();
      }

      if (current()) {
        _c.state.isGenerating = false;
        _c.state.notify();
      }

      while (current()) {
        collectReady(); // gather any newly completed results
        if (audioQueue.isNotEmpty) {
          final (toPlay, line) = audioQueue.removeAt(0);
          _c.state.nowSpeaking = line;
          _c.state.notify();
          await _c.player.play(toPlay);
        } else if (producerDone && !completedFiles.containsKey(nextToQueue)) {
          break; // nothing left to play or generate
        } else {
          futureReady = Completer<void>();
          await futureReady.future;
          collectReady();
        }
      }

      await producerFuture; // ensure producer finishes cleanly
    } on ElevenLabsApiException catch (e) {
      print('TTS ElevenLabs streaming error: $e');
      _c.state.lastError = e.message;
    } catch (e) {
      print('TTS streaming error: $e');
    } finally {
      if (epoch == _c.state.epoch) {
        _c.state.isSpeaking = false;
        _c.state.isGenerating = false;
        _c.state.generationProgress = 0.0;
        _c.state.currentMessageId = null;
        _c.state.nowSpeaking = null;
        _c.state.notify();
      }
      cleanupTtsFiles(tempFiles);
    }
  }
}
