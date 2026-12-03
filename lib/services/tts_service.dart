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
import 'package:front_porch_ai/services/audio_playback.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/voice_manager.dart';
import 'package:front_porch_ai/services/tts_engine.dart';
import 'package:front_porch_ai/services/kokoro_engine.dart';
import 'package:front_porch_ai/services/openai_tts_engine.dart';
import 'package:front_porch_ai/services/elevenlabs_tts_engine.dart';
import 'package:front_porch_ai/services/tts/sherpa_piper_engine.dart';
import 'package:front_porch_ai/services/tts_voice_info.dart';
import 'package:front_porch_ai/services/tts_playback/tts_playback.dart';

class TtsService extends ChangeNotifier {
  final StorageService _storageService;
  final VoiceManager _voiceManager;

  final SherpaPiperEngine _piperNative = SherpaPiperEngine();
  late final TtsWavPlayer _player = TtsWavPlayer(onUnavailable: () => _state.lastError = AudioPlayback.missingMessage);
  final TtsReplayCache _cache = TtsReplayCache();
  late final TtsPlaybackState _state = TtsPlaybackState(_notify);
  late final TtsContext _context = TtsContext(
    storage: _storageService,
    voiceManager: _voiceManager,
    state: _state,
    player: _player,
    cache: _cache,
    piper: _piperNative,
    activeEngine: () => activeEngine,
    stop: () => stop(),
  );
  late final TtsSpeaker _speaker = TtsSpeaker(_context);
  late final TtsStreamer _streamer = TtsStreamer(_context);
  late final TtsHeadlessGenerator _headless = TtsHeadlessGenerator(_context);

  late final KokoroEngine _kokoroEngine = KokoroEngine(_storageService);
  final OpenAiTtsEngine _openaiEngine = OpenAiTtsEngine();
  final ElevenLabsTtsEngine _elevenlabsEngine = ElevenLabsTtsEngine();

  bool get isSpeaking => _state.isSpeaking;
  bool get isGenerating => _state.isGenerating;
  String? get currentMessageId => _state.currentMessageId;

  String? get nowSpeaking => _state.nowSpeaking;
  double get generationProgress => _state.generationProgress;
  double get modelDownloadProgress => _state.modelDownloadProgress;
  bool get isDownloadingModel => _state.isDownloadingModel;

  String? get lastError => _state.lastError;
  void clearError() {
    _state.lastError = null;
    _notify();
  }

  Future<void> speak(String text, {String? voiceKey, String? messageId}) =>
      _speaker.speak(text, voiceKey: voiceKey, messageId: messageId);

  Future<void> speakStreaming(Stream<String> sentenceStream, {String? voiceKey}) =>
      _streamer.speakStreaming(sentenceStream, voiceKey: voiceKey);

  Future<File?> generateAudioFile(String text, {String? voiceKey}) =>
      _headless.generateAudioFile(text, voiceKey: voiceKey);

  TtsEngine get activeEngine {
    switch (_storageService.ttsSettings.ttsEngine) {
      case 'openai':
        _openaiEngine.apiKey = _storageService.ttsSettings.openaiTtsApiKey;
        _openaiEngine.model = _storageService.ttsSettings.openaiTtsModel;
        _openaiEngine.baseUrl = _storageService.ttsSettings.openaiTtsBaseUrl;
        return _openaiEngine;
      case 'elevenlabs':
        _elevenlabsEngine.apiKey = _storageService.ttsSettings.elevenlabsApiKey;
        _elevenlabsEngine.model = _storageService.ttsSettings.elevenlabsModel;
        _elevenlabsEngine.stability = _storageService.ttsSettings.elevenlabsStability;
        _elevenlabsEngine.similarityBoost = _storageService.ttsSettings.elevenlabsSimilarity;
        _elevenlabsEngine.style = _storageService.ttsSettings.elevenlabsStyle;
        return _elevenlabsEngine;
      case 'kokoro':
        return _kokoroEngine;
      default:
        return _kokoroEngine; // Piper handled separately for backward compat
    }
  }

  bool get _isPiperEngine => _storageService.ttsSettings.ttsEngine == 'piper';

  List<TtsVoiceInfo> _currentAvailableVoices = const [];

  String _voicesCacheEngine = '';

  List<TtsVoiceInfo> get activeVoices {
    if (_voicesCacheEngine != _storageService.ttsSettings.ttsEngine) {
      unawaited(Future(refreshAvailableVoices));
      return _piperSafeFallback;
    }
    return _currentAvailableVoices.isNotEmpty ? _currentAvailableVoices : _piperSafeFallback;
  }

  List<TtsVoiceInfo> get _piperSafeFallback => _isPiperEngine ? const [] : activeEngine.availableVoices;

  Future<void> refreshAvailableVoices() async {
    _voicesCacheEngine = _storageService.ttsSettings.ttsEngine;
    if (_isPiperEngine) {
      try {
        _currentAvailableVoices = await _voiceManager.getInstalledPiperVoicesAsTtsVoiceInfo();
      } catch (e) {
        print('TTS: Failed to refresh Piper voices: $e');
        _currentAvailableVoices = const [];
      }
    } else {
      _currentAvailableVoices = activeEngine.availableVoices;
    }
    _notify();
  }

  Future<bool> downloadModel() async {
    if (_state.isDownloadingModel) return false; // already downloading
    _state.isDownloadingModel = true;
    _state.modelDownloadProgress = 0.0;
    _notify();

    try {
      final ready = await activeEngine.ensureModelReady(
        onProgress: (p) {
          _state.modelDownloadProgress = p;
          _notify();
        },
      );
      return ready;
    } catch (e) {
      print('TTS downloadModel error: $e');
      return false;
    } finally {
      _state.isDownloadingModel = false;
      _notify();
    }
  }

  Future<bool> isModelDownloaded() => activeEngine.isAvailable;

  TtsService(this._storageService, this._voiceManager) {
    unawaited(refreshAvailableVoices());
  }

  bool _disposed = false;

  void releaseLocalEngine() {
    _kokoroEngine.shutdown();
    _piperNative.shutdown();
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    _cache.clear();
    releaseLocalEngine();
    _player.dispose();
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> stop() async {
    _state.isSpeaking = false;
    _state.isGenerating = false;
    _state.generationProgress = 0.0;
    _state.currentMessageId = null;
    _state.nowSpeaking = null;

    await _player.stop();
    if (_disposed) return;
    _notify();
  }
}
