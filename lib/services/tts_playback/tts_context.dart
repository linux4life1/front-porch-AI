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

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:front_porch_ai/services/engine_health.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/tts/sherpa_piper_engine.dart';
import 'package:front_porch_ai/services/tts_engine.dart';
import 'package:front_porch_ai/services/voice_manager.dart';

import '../../models/zonos_accent.dart' show zonosEngineId;
import '../tts/sherpa_kokoro_engine.dart';
import '../tts/zonos_engine.dart';
import 'tts_replay_cache.dart';
import 'speech_direction.dart';
import 'speech_render.dart';
import 'tts_wav_player.dart';
import 'tts_text.dart';

class TtsPlaybackState {
  TtsPlaybackState(this._notify);

  final void Function() _notify;

  int epoch = 0;
  bool isSpeaking = false;
  bool isGenerating = false;
  String? currentMessageId;
  String? nowSpeaking;
  double generationProgress = 0.0;
  double modelDownloadProgress = 0.0;
  bool isDownloadingModel = false;

  String? lastError;

  Future<bool> downloadModel(TtsEngine Function() engine) async {
    if (isDownloadingModel) return false; // already downloading
    lastError = null;
    isDownloadingModel = true;
    modelDownloadProgress = 0.0;
    _notify();

    try {
      return await engine().ensureModelReady(
        onProgress: (p) {
          modelDownloadProgress = p;
          _notify();
        },
      );
    } catch (e) {
      lastError = e.toString();
      print('TTS downloadModel error: $e');
      return false;
    } finally {
      isDownloadingModel = false;
      _notify();
    }
  }

  void notify() => _notify();
}

class TtsContext {
  TtsContext({
    required this.storage,
    this.onLocalFallback,
    required this.voiceManager,
    required this.state,
    required this.player,
    required this.cache,
    required this._piper,
    required this._activeEngine,
    required this._stop,
  });

  final StorageService storage;
  final VoiceManager voiceManager;
  final TtsPlaybackState state;
  final TtsWavPlayer player;
  final TtsReplayCache cache;
  final SherpaPiperEngine _piper;
  final TtsEngine Function() _activeEngine;
  final Future<void> Function() _stop;

  TtsEngine get activeEngine => _activeEngine();

  Future<void> stop() => _stop();

  final void Function()? onLocalFallback;

  // These playback paths serve non-ZONOS engines only. Never hand a
  // host-local reference to an unrelated engine, even via a stale default.
  String playbackVoice(String? assignment, {bool notify = true}) {
    if (assignment != null && assignment.isNotEmpty) {
      if (!assignment.startsWith('zonos-ref-')) return assignment;
      if (notify) onLocalFallback?.call();
    }
    final fallback = storage.ttsSettings.ttsVoiceModel;
    return fallback.startsWith('zonos-ref-') ? '' : fallback;
  }

  // Keep automatic cast allocation out of the narrator's inherited slot
  // without turning a global preference into an explicit voice assignment.
  String castNarrator(String? assignment) {
    final settings = storage.ttsSettings;
    if (settings.ttsEngine == zonosEngineId) {
      return resolveZonosVoice(activeEngine.availableVoices, voiceKey: assignment, globalVoice: settings.ttsVoiceModel, accent: null).voice;
    }
    final voice = playbackVoice(assignment, notify: false);
    if (settings.ttsEngine != 'kokoro' || SherpaKokoroEngine.speakerIds.containsKey(voice)) return voice;
    if (voice.isEmpty) return SherpaKokoroEngine.defaultVoice;
    final id = SherpaKokoroEngine.resolveSpeakerId(voice);
    return SherpaKokoroEngine.speakerIds.entries.firstWhere((entry) => entry.value == id).key;
  }

  bool get isPiperEngine => storage.ttsSettings.ttsEngine == 'piper';

  final _emotion = LocalSpeechEmotion();
  SpeechDirector director() => SpeechDirector(storage.ttsSettings, readEmotion: (text) => _emotion.read(storage.rootPath, text));
  String sanitize(String text) {
    final s = storage.ttsSettings;
    return sanitizeTtsText(text, replaceCurlyQuotes: s.ttsReplaceCurlyQuotes, ignoreAsterisks: s.ttsIgnoreAsterisks, narrateQuotedOnly: s.ttsNarrateQuotedOnly);
  }

  Future<bool> ensurePiperVoice(String voice) async {
    final root = storage.rootPath;
    if (root == null) return false;
    try {
      final ok = await SherpaPiperEngine.ensureVoice(root, voice);
      if (!ok) {
        state.lastError =
            'The voice "$voice" has no engine model on this machine. '
            'Official voices re-download from the Voice Model Browser; a '
            'custom voice can be re-imported there via "Add custom voice".';
        EngineHealth.instance.reportFailure(EngineHealth.piper, 'no sherpa export for "$voice"', expected: true);
      }
      return ok;
    } catch (e) {
      state.lastError = 'Piper voice download failed: $e';
      EngineHealth.instance.reportFailure(EngineHealth.piper, 'voice download failed: $e');
      return false;
    }
  }

  Future<File?> piperGenerateWav(String voice, String text, int index, double speed) async {
    try {
      final wav = await _piper.generate(
        root: storage.rootPath!,
        voiceKey: voice,
        text: text,
        speed: speed,
        outputPath: p.join(Directory.systemTemp.path, 'piper_tts_${DateTime.now().millisecondsSinceEpoch}_$index.wav'),
      );
      EngineHealth.instance.reportNative(EngineHealth.piper);
      return wav;
    } catch (e) {
      print('[TTS-Native] piper generation failed: $e');
      EngineHealth.instance.reportFailure(EngineHealth.piper, 'generation failed: $e');
      return null;
    }
  }
}
