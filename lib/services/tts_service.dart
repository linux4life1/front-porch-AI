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

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/database/character_voice_receipts.dart';

import 'storage/settings/tts_settings.dart';
import 'tts/voice_creation/voice_creation.dart';
import 'package:front_porch_ai/services/tts/zonos_engine.dart';
import 'package:front_porch_ai/services/tts/zonos_model_pack.dart';
import 'package:front_porch_ai/models/zonos_accent.dart';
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
import 'package:front_porch_ai/services/tts_playback/speech_passages.dart' show SpeechPassage;
import 'package:front_porch_ai/services/tts_playback/tts_playback.dart';
import 'tts_playback/cast_playback.dart';
import 'chat/scenario_speech.dart';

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
    onLocalFallback: () {
      _voiceNotice = creatorChatStatus;
      _notify();
    },
  );
  late final TtsSpeaker _speaker = TtsSpeaker(_context);
  late final TtsStreamer _streamer = TtsStreamer(_context);
  late final TtsHeadlessGenerator _headless = TtsHeadlessGenerator(_context);
  late final KokoroEngine _kokoroEngine = KokoroEngine(_storageService);
  late final ZonosEngine _zonos = ZonosEngine(
    _storageService,
    onModelChanged: _notify,
    isVoiceReferenced: _isVoiceReferenced,
    isVoiceCommitted: (id) async => await _voiceSaveDatabase?.call()?.hasCommittedCharacterVoice(id) ?? false,
    reserveVoiceActivation: (target, operation, expiry) async {
      final db = _voiceSaveDatabase?.call();
      if (db == null) throw StateError('The character database is unavailable.');
      await db.reserveCharacterVoiceActivation(target, operation, expiry);
    },
    releaseVoiceActivation: (operation) async => await _voiceSaveDatabase?.call()?.releaseCharacterVoiceActivation(operation),
    currentVoiceActivation: (target) async => await _voiceSaveDatabase?.call()?.pendingCharacterVoiceOperation(target),
  );
  VoiceCreation? _creator;
  VoiceCreation get voiceCreation => _creator ??= VoiceCreation(
    modelDirectory: () => _storageService.modelsDir,
    renderer: _zonos,
    liveSpeech: () => _liveSpeechRequests != 0 || isSpeaking || isGenerating,
    onChanged: _notify,
    saveDatabase: _voiceSaveDatabase,
    castCards: _castCards,
  );
  int _liveSpeechRequests = 0;

  Future<T> _withLiveSpeech<T>(Future<T> Function() play) async {
    _liveSpeechRequests++;
    try {
      if (_creator?.active == true) await _creator!.preempt();
      return await play();
    } finally {
      _liveSpeechRequests--;
    }
  }

  final OpenAiTtsEngine _openaiEngine = OpenAiTtsEngine();
  final ElevenLabsTtsEngine _elevenlabsEngine = ElevenLabsTtsEngine();
  bool get isSpeaking => _cast.messageId != null || _state.isSpeaking;
  bool get isGenerating => _state.isGenerating;
  String? get currentMessageId => _cast.messageId ?? _state.currentMessageId;
  String? get nowSpeaking => _state.nowSpeaking;
  double get generationProgress => _state.generationProgress;
  double get modelDownloadProgress => _state.modelDownloadProgress;
  bool get isDownloadingModel => _state.isDownloadingModel;
  String? get lastError => _state.lastError;
  void clearError() {
    _state.lastError = null;
    _notify();
  }
  String? _voiceNotice;
  String? takeVoiceNotice() {
    final value = _voiceNotice;
    _voiceNotice = null;
    return value;
  }

  String get creatorChatStatus {
    final settings = _storageService.ttsSettings;
    if (!settings.ttsEnabled) return 'Speech is off. Enable speech and ZONOS3 for chat. This affects all characters.';
    if (!usesZonos) {
      final engine = _isPiperEngine ? 'Piper' : activeEngine.engineName;
      final id = settings.ttsVoiceModel;
      final fallback = id.isEmpty || id.startsWith('zonos-ref-')
          ? 'Choose a global $engine voice for chat.'
          : 'Chat uses the global $engine voice (${activeVoices.where((v) => v.id == id).firstOrNull?.name ?? id}) without this accent.';
      return '$fallback Switching to ZONOS3 affects all characters.';
    }
    if (!supportsZonos) return 'ZONOS3 is unavailable on this host.';
    return zonosModelStatus.phase.chatStatus;
  }

  Future<void> setZonosGlobalVoice(String id) {
    Future<void> select() {
      if (!usesZonos) throw StateError('The speech engine changed. Reopen Voice & Media.');
      return _storageService.ttsSettings.setTtsVoiceModel(id);
    }
    return id.startsWith('zonos-ref-') ? voiceCreation.withAssignment(id, null, select) : select();
  }

  bool get usesZonos => _storageService.ttsSettings.ttsEngine == zonosEngineId;
  bool get supportsZonos => _zonos.supported;
  bool get supportsDelivery => _zonos.supportsDelivery;
  bool get hasZonosPack => _zonos.hasFiles;
  bool? get zonosSteeringReady => _zonos.steeringReady;
  ZonosModelStatus get zonosModelStatus => _zonos.modelStatus;
  Future<void> checkZonosModels() => _zonos.checkModelPack();
  Future<bool> downloadZonosModels() => _zonos.ensureModelReady();
  bool cancelZonosModelDownload() => _zonos.cancelModelDownload();
  bool get canStreamZonos => _settingsChangesPending == 0 && usesZonos && supportsZonos && _storageService.ttsSettings.ttsEnabled;
  bool _ownsZonos(int epoch) => !_disposed && epoch == _speechEpoch && canStreamZonos;
  Future<bool> get zonosReady => _zonos.isAvailable;
  int get zonosRate => zonosOutputRate(_storageService.ttsSettings.ttsSpeechRate);

  Future<void> speak(String text, {String? voiceKey, String? messageId}) => _withLiveSpeech(
    () =>
        usesZonos ? _speakZonos(Stream.value(text), voiceKey: voiceKey, messageId: messageId) : _speaker.speak(text, voiceKey: voiceKey, messageId: messageId),
  );
  Future<void> speakCharacter(String text, {String? voiceKey, String? messageId, ZonosAccent? accent}) => usesZonos
      ? _withLiveSpeech(() => _speakZonos(Stream.value(text), voiceKey: voiceKey, messageId: messageId, accent: accent))
      : speak(text, voiceKey: voiceKey, messageId: messageId);

  Future<void> previewZonosVoice(String? voiceKey, ZonosAccent? accent, {required String messageId, required bool Function() isOpen, bool expression = false}) {
    final text = expression ? _storageService.ttsSettings.expressionExample : zonosPreviewLine;
    return _withLiveSpeech(() => _speakZonos(Stream.value(text), voiceKey: voiceKey, accent: accent, messageId: messageId, isOpen: isOpen));
  }

  Future<void> speakStreaming(Stream<String> sentenceStream, {String? voiceKey}) =>
      _withLiveSpeech(() => usesZonos ? _speakZonos(sentenceStream, voiceKey: voiceKey) : _streamer.speakStreaming(sentenceStream, voiceKey: voiceKey));
  Future<void> speakCharacterStreaming(Stream<String> sentences, {String? voiceKey, ZonosAccent? accent}) =>
      usesZonos ? _withLiveSpeech(() => _speakZonos(sentences, voiceKey: voiceKey, accent: accent)) : speakStreaming(sentences, voiceKey: voiceKey);

  int _speechEpoch = 0;
  StreamIterator<SpeechPassage>? _sentences;

  Future<({String voice, ZonosAccent? accent})> _zonosVoice(String? voiceKey, ZonosAccent? accent) async {
    final global = _storageService.ttsSettings.ttsVoiceModel;
    await _zonos.recoverVoice(voiceKey);
    if (global != voiceKey) await _zonos.recoverVoice(global);
    return resolveZonosVoice(_zonos.availableVoices, voiceKey: voiceKey, globalVoice: global, accent: accent);
  }

  Future<int?> _claimZonosSpeech() async {
    final stopping = stop();
    final epoch = _speechEpoch;
    await stopping;
    return _ownsZonos(epoch) ? epoch : null;
  }

  Stream<Uint8List> streamZonos(String text, {String? voiceKey, ZonosAccent? accent, required int rate, bool Function()? isCurrent}) async* {
    _liveSpeechRequests++;
    try {
      if (_creator?.active == true) await _creator!.preempt();
      final epoch = await _claimZonosSpeech();
      if (epoch == null || !_ownsZonos(epoch) || isCurrent?.call() == false) throw const ZonosSpeechCancelled();
      final voice = await _zonosVoice(voiceKey, accent);
      yield* renderZonosLines(_zonos, _context.director(), SpeechPassage(text), voice, rate, () => _ownsZonos(epoch) && isCurrent?.call() != false);
      if (!_ownsZonos(epoch) || isCurrent?.call() == false) throw const ZonosSpeechCancelled();
    } finally {
      _liveSpeechRequests--;
    }
  }

  Future<void> _speakZonos(Stream<String> sentences, {String? voiceKey, String? messageId, ZonosAccent? accent, bool Function()? isOpen, int? castEpoch}) async {
    final epoch = castEpoch ?? await _claimZonosSpeech();
    if (epoch == null || !_ownsZonos(epoch) || isOpen?.call() == false) return;
    final director = _context.director();
    final input = _sentences = StreamIterator(director.passages(sentences));
    _state.lastError = null;
    _state.currentMessageId = messageId;
    _state.isSpeaking = true;
    _notify();
    try {
      final voice = await _zonosVoice(voiceKey, accent);
      if (voiceKey?.startsWith('zonos-ref-') == true && voice.voice != voiceKey && _ownsZonos(epoch)) {
        final name = _zonos.availableVoices.firstWhere((v) => v.id == voice.voice).name;
        _voiceNotice = 'This voice isn’t installed on this computer. Using $name without the character accent.';
        _notify();
      }
      final rate = zonosRate;
      bool owned() => _ownsZonos(epoch) && isOpen?.call() != false;
      while (owned() && await input.moveNext()) {
        if (!owned()) break;
        await renderZonosLines(
          _zonos,
          director,
          input.current,
          voice,
          rate,
          owned,
          onSpeaking: (text) {
            _state.nowSpeaking = text;
            _notify();
          },
        ).drain<void>();
      }
    } catch (error) {
      if (epoch == _speechEpoch) _state.lastError = error.toString();
    } finally {
      await input.cancel();
      if (epoch == _speechEpoch) {
        _sentences = null;
        _state.isSpeaking = false;
        _state.nowSpeaking = null;
        _state.currentMessageId = null;
        _notify();
      }
    }
  }

  Future<TtsVoiceInfo?> importZonosVoice(String name, Uint8List wave) => _withLiveSpeech(() => _importZonosVoice(name, wave));

  Future<TtsVoiceInfo?> _importZonosVoice(String name, Uint8List wave) async {
    final epoch = await _claimZonosSpeech();
    if (epoch == null || !_ownsZonos(epoch)) return null;
    final voice = await _zonos.importVoice(name, wave, () => _ownsZonos(epoch));
    if (voice != null) await refreshAvailableVoices();
    return voice;
  }

  Future<File?> generateAudioFile(String text, {String? voiceKey}) =>
      usesZonos ? generateZonosAudioFile(text, voiceKey: voiceKey) : _withLiveSpeech(() => _headless.generateAudioFile(text, voiceKey: voiceKey));

  Future<File?> generateZonosAudioFile(String text, {String? voiceKey, ZonosAccent? accent, bool Function()? isCurrent}) =>
      _withLiveSpeech(() => _generateZonosAudioFile(text, voiceKey, accent, isCurrent));

  Future<File?> _generateZonosAudioFile(String text, String? voiceKey, ZonosAccent? accent, bool Function()? isCurrent) async {
    final epoch = await _claimZonosSpeech();
    if (epoch == null || !_ownsZonos(epoch) || isCurrent?.call() == false) return null;
    try {
      final voice = await _zonosVoice(voiceKey, accent);
      final rate = zonosRate;
      final chunks = renderZonosLines(_zonos, _context.director(), SpeechPassage(text), voice, rate, () => _ownsZonos(epoch) && isCurrent?.call() != false);
      final file = await ZonosEngine.saveZonosWav(chunks, rate);
      if (_ownsZonos(epoch) && isCurrent?.call() != false) return file;
      await file?.delete();
      return null;
    } catch (error) {
      if (epoch == _speechEpoch) {
        _state.lastError = error.toString();
        _notify();
      }
      return null;
    }
  }

  TtsEngine get activeEngine {
    switch (_storageService.ttsSettings.ttsEngine) {
      case zonosEngineId:
        return _zonos;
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

  // Assignment is independent of the host-wide playback engine.
  List<TtsVoiceInfo> get characterVoices =>
      characterVoiceChoices([...activeVoices, if (!usesZonos || !supportsZonos) ..._zonos.availableVoices.where((v) => v.id.startsWith('zonos-ref-'))]);

  String previousVoiceLabel(String id) {
    if (id.isEmpty) return 'the global voice';
    return characterVoices.where((v) => v.id == id).firstOrNull?.name ??
        _zonos.availableVoices.where((v) => v.id == id).firstOrNull?.name ??
        'the previous voice';
  }

  List<TtsVoiceInfo> get activeVoices {
    if (usesZonos && supportsZonos) return _zonos.availableVoices;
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
    } else if (!usesZonos || !supportsZonos) {
      _currentAvailableVoices = activeEngine.availableVoices;
    }
    try {
      // Only character editors need the created-voice library across engines.
      // Headless speech clients can run without local model storage.
      if ((usesZonos && supportsZonos) || (_voiceSaveDatabase != null && await (await _zonos.voiceCatalog()).directory.exists())) {
        await _zonos.refreshVoices();
      }
    } on FileSystemException catch (error) {
      debugPrint('ZONOS3 voice catalog unavailable: $error');
    }
    _notify();
  }

  Future<bool> downloadModel() async {
    if (usesZonos) return downloadZonosModels();
    if (_state.isDownloadingModel) return false; // already downloading
    _state.lastError = null;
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
      _state.lastError = e.toString();
      print('TTS downloadModel error: $e');
      return false;
    } finally {
      _state.isDownloadingModel = false;
      _notify();
    }
  }

  Future<bool> isModelDownloaded() => activeEngine.isAvailable;

  final Future<bool> Function(String id)? _isVoiceReferenced;
  final AppDatabase? Function()? _voiceSaveDatabase;
  final CastCards? _castCards;
  TtsService(this._storageService, this._voiceManager, {this._isVoiceReferenced, this._voiceSaveDatabase, this._castCards}) {
    unawaited(refreshAvailableVoices());
    if (usesZonos && supportsZonos) unawaited(_warmZonosPack());
  }

  Future<void> _warmZonosPack() async {
    try {
      await checkZonosModels();
    } catch (error) {
      debugPrint('ZONOS3 model verification failed: $error');
    }
  }

  bool _disposed = false;

  Future<void> _settingsChanges = Future.value();
  int _settingsChangesPending = 0;

  Future<void> _changeSettings(Future<void> Function() change) {
    _settingsChangesPending++;
    final future = _settingsChanges.then((_) => change()).whenComplete(() {
      _settingsChangesPending--;
      _notify();
    });
    _settingsChanges = future.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {
        debugPrint('TTS settings change failed: $error');
      },
    );
    return future;
  }

  Future<void> setEnabled(bool enabled) => _changeSettings(() async {
    if (!enabled) await stop();
    await _storageService.ttsSettings.setTtsEnabled(enabled);
    if (!enabled) {
      releaseLocalEngine();
      await _zonos.shutdown();
    }
  });

  Future<void> selectEngine(String id) => _changeSettings(() async {
    if (id == _storageService.ttsSettings.ttsEngine || (id == zonosEngineId && !supportsZonos)) return;
    await stop();
    if (usesZonos) await _zonos.shutdown();
    await _storageService.ttsSettings.setTtsEngine(id);
    await refreshAvailableVoices();
    if (usesZonos && supportsZonos) unawaited(_warmZonosPack());
  });

  void releaseLocalEngine() {
    _kokoroEngine.shutdown();
    _piperNative.shutdown();
    unawaited(_zonos.shutdown());
  }

  @override
  void dispose() {
    _disposed = true;
    _creator?.dispose();
    stop();
    _cache.clear();
    releaseLocalEngine();
    _player.dispose();
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }
  TtsSettings get castSettings => _storageService.ttsSettings;
  String castNarrator(String? voice) => _context.castNarrator(voice);
  bool audible(String text) => _context.sanitize(text).isNotEmpty;
  final _cast = CastPlayback();

  Future<void> speakCast(List<SpeechPart> parts, {required String messageId, String? narrator, ZonosAccent? accent, required bool Function() isCurrent}) =>
      _cast.run(parts, id: messageId, changed: _notify, current: () => !_disposed && isCurrent(), stop: _stopPlayback, prepare: _creator?.preempt,
        speak: (part, owned) async {
          if (!owned() || !audible(part.text)) return;
          if (usesZonos) {
            await _speakZonos(Stream.value(part.text), voiceKey: part.voice, messageId: messageId,
                accent: part.voice == narrator ? accent : null, isOpen: owned, castEpoch: _speechEpoch);
          } else {
            await _speaker.speak(part.text, voiceKey: part.voice, messageId: messageId, owned: owned);
          }
        },
      );

  Future<void> stop() {
    _cast.cancel();
    return _stopPlayback();
  }

  Future<void> _stopPlayback() async {
    _speechEpoch++;
    _state.epoch++;
    final input = _sentences;
    _sentences = null;
    final stopping = [if (input != null) input.cancel(), _zonos.cancel(), _player.stop()];
    _state.isSpeaking = false;
    _state.isGenerating = false;
    _state.generationProgress = 0.0;
    _state.currentMessageId = null;
    _state.nowSpeaking = null;

    await Future.wait(stopping);
    if (_disposed) return;
    _notify();
  }
}
