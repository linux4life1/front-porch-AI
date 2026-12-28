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

import 'package:front_porch_ai/services/elevenlabs_tts_engine.dart';
import 'package:front_porch_ai/services/kokoro_chunk.dart';
import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/services/kokoro_engine.dart';
import 'package:front_porch_ai/services/ordered_audio_collector.dart';
import 'package:front_porch_ai/utils/utils.dart';

import 'speech_render.dart';
import 'tts_context.dart';
import 'tts_text.dart';

class TtsSpeaker {
  TtsSpeaker(this._c);

  final TtsContext _c;

  OrderedAudioCollector? _audioCollector;

  int _ticket = 0;

  Future<void> speak(String text, {String? voiceKey, String? messageId, bool Function()? owned}) async {
    if (!_c.storage.ttsSettings.ttsEnabled) {
      print('TTS: disabled, skipping');
      return;
    }

    _c.state.lastError = null;
    final stopping = owned == null ? _c.stop() : null;
    final epoch = _c.state.epoch;
    await stopping;
    if (_c.state.epoch != epoch || owned?.call() == false) return;

    final myTicket = _ticket + 1;
    _ticket = myTicket;
    bool stillMine() => _ticket == myTicket && _c.state.epoch == epoch && owned?.call() != false;
    bool mine() => _c.state.isSpeaking && stillMine();

    var voice = _c.playbackVoice(voiceKey);
    if (voice.isEmpty) {
      print('TTS: no voice configured');
      _c.state.lastError = 'Pick a voice in Settings → Text-to-Speech first.';
      _c.state.notify();
      return;
    }
    if (voiceKey != null && voiceKey == voice && voiceKey != _c.storage.ttsSettings.ttsVoiceModel) {
      print(
        'TTS: using this character\'s assigned voice "$voiceKey" instead of '
        'the global voice "${_c.storage.ttsSettings.ttsVoiceModel}".',
      );
    }

    if (_c.isPiperEngine && !await _c.voiceManager.isVoiceInstalled(voice)) {
      print(
        'TTS WARNING: Character voice "$voice" not found for Piper engine. '
        'Falling back to global Piper voice. (This usually means a character '
        'was assigned a Kokoro voice while Piper was selected.)',
      );
      voice = _c.playbackVoice(null);
      if (voice.isEmpty) return;
    }

    if (!stillMine()) return;
    final plan = await _c.director().prepare(text, current: stillMine);
    if (!stillMine()) return;
    final sanitized = plan.spoken;
    if (sanitized.trim().isEmpty) {
      print('TTS: text empty after sanitization');
      return;
    }

    final speed = _c.storage.ttsSettings.ttsSpeechRate;

    final textHash = plan.replayKey(_c.storage.ttsSettings);
    final cached = _c.cache.hit(messageId: messageId, textHash: textHash, voice: voice, engine: _c.storage.ttsSettings.ttsEngine, speed: speed);
    if (cached != null) {
      print('TTS: cache hit for message $messageId');
      _c.state.isSpeaking = true;
      _c.state.isGenerating = false;
      _c.state.currentMessageId = messageId;
      _c.state.notify();
      try {
        await _c.player.play(cached);
      } catch (e) {
        print('TTS cache playback error: $e');
      } finally {
        if (stillMine()) {
          _c.state.isSpeaking = false;
          _c.state.currentMessageId = null;
          _c.state.notify();
        }
      }
      return;
    }

    _c.cache.clear();

    print('TTS: engine=${_c.storage.ttsSettings.ttsEngine}, voice=$voice, text="${sanitized.substring(0, sanitized.length.clamp(0, 60))}..."');
    _c.state.isSpeaking = true;
    _c.state.isGenerating = true;
    _c.state.generationProgress = 0.0;
    _c.state.currentMessageId = messageId;
    _c.state.notify();

    try {
      if (_c.storage.ttsSettings.ttsEngine == 'kokoro') {
        final ready = await _c.activeEngine.ensureModelReady(
          onProgress: (p) {
            _c.state.modelDownloadProgress = p;
            _c.state.isDownloadingModel = p < 1.0;
            _c.state.notify();
          },
        );
        _c.state.isDownloadingModel = false;
        if (!ready || !mine()) {
          print('TTS: Kokoro model not ready');
          return;
        }

        if (_c.activeEngine is KokoroEngine) {
          unawaited((_c.activeEngine as KokoroEngine).ensureWorkersWarm());
        }
      }

      final bool isKokoro = _c.storage.ttsSettings.ttsEngine == 'kokoro';
      final bool isPiper = _c.isPiperEngine;

      if (isKokoro || isPiper) {
        final engineName = isPiper ? 'Piper' : 'Kokoro';
        final modeLabel = _c.storage.ttsSettings.ttsNarrateQuotedOnly
            ? 'Only Quotes'
            : _c.storage.ttsSettings.ttsIgnoreAsterisks
            ? 'Ignore Asterisks'
            : 'Verbatim';
        debugPrint('[TtsService] $engineName single full-text generation ($modeLabel mode)');

        _c.state.generationProgress = 0.01;
        _c.state.isGenerating = true;
        _c.state.notify();

        List<File> generatedWavs = [];

        if (isPiper) {
          if (!await _c.ensurePiperVoice(voice)) {
            _c.state.isGenerating = false;
            _c.state.notify();
            return;
          }

          final bool readEverythingMode = !_c.storage.ttsSettings.ttsIgnoreAsterisks && !_c.storage.ttsSettings.ttsNarrateQuotedOnly;

          final List<KokoroChunk> chunks;
          if (readEverythingMode) {
            chunks = KokoroChunker.splitFixedCharacterCount(
              text: sanitized,
              voice: voice,
              speed: speed,
              lang: 'en-us',
              modelPath: '',
              voicesPath: '',
              chunkSize: KokoroChunker.verbatimChunkSize,
            );
          } else {
            chunks = KokoroChunker.split(text: sanitized, voice: voice, speed: speed, lang: 'en-us', modelPath: '', voicesPath: '', maxChars: 450);
          }

          final total = chunks.length;
          for (int i = 0; i < total; i++) {
            if (!mine()) break;

            final wav = await _c.piperGenerateWav(voice, chunks[i].text, i, speed);
            if (wav != null) {
              generatedWavs.add(wav);
            }

            _c.state.generationProgress = (i + 1) / total;
            _c.state.notify();
          }
        } else {
          final wav = await _c.activeEngine.generateAudio(
            sanitized,
            voice,
            speed,
            onProgress: (progress) {
              _c.state.generationProgress = progress;
              _c.state.notify();
            },
          );

          if (wav != null) {
            generatedWavs = [wav];
          }
        }

        if (!mine()) {
          cleanupTtsFiles(generatedWavs);
          return;
        }

        _c.state.isGenerating = false;
        _c.state.notify();

        if (generatedWavs.isNotEmpty) {
          File? finalAudio;

          if (generatedWavs.length == 1) {
            finalAudio = generatedWavs.first;
          } else {
            finalAudio = await WavUtils.concatenateWavFiles(generatedWavs);
            cleanupTtsFiles(generatedWavs);
          }

          if (finalAudio != null) {
            if (!mine()) {
              cleanupTtsFiles([finalAudio]);
              return;
            }
            await _c.cache.store(
              finalAudio,
              messageId: messageId,
              textHash: textHash,
              voice: voice,
              engine: _c.storage.ttsSettings.ttsEngine,
              speed: speed,
            );

            if (mine()) await _c.player.play(finalAudio);
          }
        } else {
          _c.state.generationProgress = 0.0;
          _c.state.notify();
        }

        return; // finally block will reset speaking state
      }

      final sentences = plan.requests;
      final wavFiles = <File?>[]; // Filled via OrderedAudioCollector for Kokoro

      if (_c.storage.ttsSettings.ttsEngine == 'elevenlabs') {
        final engine = _c.activeEngine;
        final speed = _c.storage.ttsSettings.ttsSpeechRate;
        _c.state.generationProgress = 0.5;
        _c.state.notify();
        final wav = await engine.generateAudio(sanitized, voice, speed);
        if (!mine()) {
          if (wav != null) cleanupTtsFiles([wav]);
          return;
        }
        if (wav != null) {
          wavFiles.add(wav);
        }
        _c.state.generationProgress = 1.0;
        _c.state.notify();
      } else {
        final engine = _c.activeEngine;
        final speed = _c.storage.ttsSettings.ttsSpeechRate;
        final maxConcurrency = _c.storage.ttsSettings.ttsConcurrency;

        _audioCollector = OrderedAudioCollector(maxLookahead: _c.storage.ttsSettings.ttsAudioLookahead);
        _audioCollector!.reset(); // Ensure clean state for new utterance

        debugPrint('[TtsService] Starting parallel generation of ${sentences.length} sentences (concurrency=$maxConcurrency)');

        for (int batchStart = 0; batchStart < sentences.length; batchStart += maxConcurrency) {
          if (!mine()) break;

          final batchEnd = (batchStart + maxConcurrency).clamp(0, sentences.length);
          final futures = <Future<File?>>[];

          for (int i = batchStart; i < batchEnd; i++) {
            futures.add(renderLine(engine, sentences[i], voice, speed));
          }

          final results = await Future.wait(futures);

          if (!mine()) {
            cleanupTtsFiles(results.whereType<File>().toList());
            break;
          }

          bool failed = false;
          for (int j = 0; j < results.length; j++) {
            final sentenceIndex = batchStart + j;
            final file = results[j];

            if (file == null) {
              failed = true;
              break;
            }

            final readyFiles = _audioCollector!.submit(sentenceIndex, file);
            for (final readyFile in readyFiles) {
              wavFiles.add(readyFile); // We collect in correct order
            }
          }
          if (failed) break;

          _c.state.generationProgress = batchEnd / sentences.length;
          _c.state.notify();
        }
      }

      final validWavFiles = wavFiles.whereType<File>().toList();

      if (!mine() || validWavFiles.isEmpty) {
        cleanupTtsFiles(validWavFiles);
        return;
      }

      _c.state.isGenerating = false;
      _c.state.notify();

      File? audioFile;
      if (validWavFiles.length == 1) {
        audioFile = validWavFiles.first;
      } else {
        audioFile = await WavUtils.concatenateWavFiles(validWavFiles);
        cleanupTtsFiles(validWavFiles);
      }

      if (audioFile != null && mine()) {
        await _c.cache.store(audioFile, messageId: messageId, textHash: textHash, voice: voice, engine: _c.storage.ttsSettings.ttsEngine, speed: speed);
        if (mine()) await _c.player.play(audioFile);
      } else if (audioFile != null) {
        cleanupTtsFiles([audioFile]);
      }
    } on ElevenLabsApiException catch (e) {
      print('TTS ElevenLabs error: $e');
      _c.state.lastError = e.message;
      return;
    } catch (e) {
      print('TTS error: $e');
    } finally {
      if (stillMine()) {
        _c.state.isSpeaking = false;
        _c.state.isGenerating = false;
        _c.state.generationProgress = 0.0;
        _c.state.currentMessageId = null;
        _c.state.notify();
      }
    }
  }
}
