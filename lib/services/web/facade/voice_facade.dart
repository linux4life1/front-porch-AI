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
import 'dart:typed_data';

import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/models/zonos_accent.dart';

import 'chat/message_speech_ref.dart';
import 'voice/cast_wire.dart';

import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/caption/local_caption_service.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/tts/zonos_model_pack.dart';
import 'package:front_porch_ai/services/tts/voice_creation/voice_creation.dart';
import 'package:front_porch_ai/services/web/facade/voice/voice_media_wire.dart';

typedef AudioPayload = ({Uint8List bytes, String contentType});

class VoiceFacade {
  VoiceFacade(this._tts, this._stt, this._storage, {this._chat, ExpressionClassifierService? expressions, LocalCaptionService? caption})
    : media = VoiceMediaWire(_storage, expressions: expressions, caption: caption);

  final TtsService _tts;
  final SttService _stt;
  final StorageService _storage;
  final ChatService? _chat;

  final VoiceMediaWire media;
  VoiceCreation get voiceCreation => _tts.voiceCreation;

  Future<Map<String, dynamic>> castVoices(Map<String, dynamic> data) => castWire(_chat, _tts, data);
  bool currentCast(String ref) => castTurn(_chat, ref).current;
  bool audible(String text) => _tts.audible(text);

  Future<Map<String, dynamic>> checkedStatus() async {
    // Recheck previously verified files before claiming chat is ready. Let
    // cold-start hashing run in the background while the editor loads.
    if (_tts.supportsZonos && usesZonos && _tts.zonosModelStatus.phase != ZonosModelPhase.checking) {
      await _tts.checkZonosModels();
      return _snapshot();
    }
    return status();
  }

  Map<String, dynamic> status() {
    if (_tts.supportsZonos) unawaited(_tts.checkZonosModels());
    return _snapshot();
  }

  Map<String, dynamic> _snapshot() {
    final model = _tts.zonosModelStatus;
    return {
      'creatorChatStatus': _tts.creatorChatStatus,
      'zonosSupported': _tts.supportsZonos,
      'zonosPackPresent': _tts.hasZonosPack,
      'zonosSteeringReady': ?_tts.zonosSteeringReady,
      if (_tts.supportsZonos)
        'zonosModel': {'phase': model.phase.name, 'totalBytes': ZonosModelPack.totalBytes, 'progress': model.progress, 'error': model.error},
      'zonosInstalling': model.phase == ZonosModelPhase.downloading || model.phase == ZonosModelPhase.verifying,
      'zonosInstallProgress': model.progress ?? 0,
      'zonosError': model.error,
      'expressionReady': _storage.ttsSettings.ttsEnabled && usesZonos && _tts.supportsDelivery,
      'speechMode': _storage.ttsSettings.speechMode.name,
      'expressionIntensity': _storage.ttsSettings.expressionIntensity,
      'expressionEngine': _storage.ttsSettings.expressionEngine,
      'ttsEnabled': _storage.ttsSettings.ttsEnabled,
      'ttsEngine': _storage.ttsSettings.ttsEngine,
      'sttEnabled': _storage.sttSettings.sttEnabled,
      'sttAvailable': _stt.isAvailable,
      'globalVoice': _storage.ttsSettings.ttsVoiceModel,
      'characterVoices': _tts.characterVoices.map((v) => {'id': v.id, 'name': v.name, 'gender': v.gender}).toList(),
      'voices': _tts.activeVoices.map((v) => {'id': v.id, 'name': v.name, 'gender': v.gender, 'language': v.language}).toList(),
      ...media.read(),
    };
  }

  Future<Map<String, dynamic>> apply(Map<String, dynamic> body) async {
    if (body.containsKey('speechMode') || body.containsKey('expressionIntensity')) {
      await _storage.ttsSettings.setExpression(mode: body['speechMode'], intensity: body['expressionIntensity']);
    }
    final tts = body['ttsEnabled'];
    if (tts is bool) await _tts.setEnabled(tts);
    final useZonos = body['useZonos'];
    if (useZonos == true && _tts.supportsZonos) {
      await _tts.selectEngine('zonos3');
    } else if (useZonos == false && usesZonos) {
      await _tts.selectEngine(_storage.ttsSettings.previousNonZonosEngine);
    }
    final voice = body['zonosGlobalVoice'];
    if (usesZonos && voice is String && (voice.isEmpty || voice.startsWith('zonos-ref-') || _tts.activeVoices.any((v) => v.id == voice))) {
      await _tts.setZonosGlobalVoice(voice);
    }
    final stt = body['sttEnabled'];
    if (stt is bool) await _storage.sttSettings.setSttEnabled(stt);
    await media.write(body);
    return status();
  }

  bool get usesZonos => _storage.ttsSettings.ttsEngine == zonosEngineId;
  bool get canStreamZonos => _tts.canStreamZonos;
  Future<bool> get zonosReady => _tts.zonosReady;
  int get zonosRate => _tts.zonosRate;

  Future<Map<String, dynamic>?> importZonosVoice(String name, Uint8List bytes) async {
    final voice = await _tts.importZonosVoice(name, bytes);
    return voice == null ? null : {'id': voice.id, 'name': voice.name, 'status': status()};
  }

  bool installZonos() {
    if (!_tts.supportsZonos) return false;
    unawaited(_tts.downloadZonosModels());
    return true;
  }

  String? _messageVoice(String text, String? voiceKey, int? index) => voiceKey != null && voiceKey.isNotEmpty ? voiceKey : _voiceForMessageAt(index, text);

  Future<String?> playbackWarning(String text, String? ref, String? voiceKey, {int? messageIndex}) async {
    if (!usesZonos) {
      final key = _messageVoice(text, voiceKey, messageIndex);
      return key?.startsWith('zonos-ref-') == true ? _tts.creatorChatStatus : null;
    }
    final key = ref == null ? voiceKey : _speechTurn(text, ref).speaker?.ttsVoice;
    return key != null && key.startsWith('zonos-ref-') ? voiceCreation.missingVoice(key) : null;
  }

  Stream<Uint8List> zonosSpeech(String text, {String? speechRef, String? voiceKey, required int rate, String? castRef, ZonosAccent? previewAccent}) {
    final turn = _speechSource(text, speechRef, castRef, voiceKey);
    return _tts.streamZonos(
      text,
      voiceKey: turn == null || castRef != null ? voiceKey : turn.speaker?.ttsVoice,
      accent: turn?.speaker?.zonosAccent ?? previewAccent,
      rate: rate,
      isCurrent: turn?.isCurrent,
    );
  }

  Stream<Uint8List> zonosPreview(String? voice, ZonosAccent? accent, int rate, {bool expression = false}) =>
      _tts.streamZonos(expression ? _storage.ttsSettings.expressionExample : zonosPreviewLine, voiceKey: voice, accent: accent, rate: rate);

  Future<AudioPayload?> zonosWavPreview(String? voice, ZonosAccent? accent, {bool expression = false}) async =>
      _readAudio(await _tts.generateZonosAudioFile(expression ? _storage.ttsSettings.expressionExample : zonosPreviewLine, voiceKey: voice, accent: accent));

  ({CharacterCard? speaker, bool Function() isCurrent})? _speechSource(String text, String? ref, String? castRef, String? voice) {
    if (castRef == null) return ref == null ? null : _speechTurn(text, ref);
    final source = castTurn(_chat, castRef);
    // Only narration inherits the Scenario's accent. Cast voices use their
    // own references, but every segment still belongs to this exact swipe.
    return (speaker: source.host?.ttsVoice == voice ? source.host : null, isCurrent: () => source.current);
  }

  ({CharacterCard? speaker, bool Function() isCurrent}) _speechTurn(String text, String ref) {
    final chat = _chat;
    if (chat != null) {
      final session = chat.currentSessionId;
      final line = text.trim();
      for (final message in chat.messages) {
        if (messageSpeechRef(session, message) != ref || message.displayText != line) continue;
        final speaker = zonosSpeakerForMessage(
          message,
          groupCast: chat.activeGroup != null ? chat.groupCharacters : null,
          host: chat.activeCharacter,
          sceneGuests: chat.sceneGuestCards,
        );
        return (
          speaker: speaker,
          isCurrent: () => messageSpeechRef(chat.currentSessionId, message) == ref && message.displayText == line && chat.messages.contains(message),
        );
      }
    }
    throw StateError('The conversation changed. Refresh the chat before playing this message.');
  }

  Future<AudioPayload?> speak(String text, {String? voiceKey, int? messageIndex, String? speechRef, String? castRef, ZonosAccent? previewAccent}) async {
    if (!_storage.ttsSettings.ttsEnabled || text.trim().isEmpty) return null;
    if (usesZonos) {
      final turn = _speechSource(text, speechRef, castRef, voiceKey);
      return _readAudio(
        await _tts.generateZonosAudioFile(
          text,
          voiceKey: turn == null || castRef != null ? voiceKey : turn.speaker?.ttsVoice,
          accent: turn?.speaker?.zonosAccent ?? previewAccent,
          isCurrent: turn?.isCurrent,
        ),
      );
    }
    final voice = _messageVoice(text, voiceKey, messageIndex);
    final file = await _tts.generateAudioFile(text, voiceKey: voice);
    return _readAudio(file);
  }

  Future<AudioPayload?> _readAudio(File? file) async {
    if (file == null || !await file.exists()) return null;
    try {
      final bytes = await file.readAsBytes();
      final contentType = p.extension(file.path).toLowerCase() == '.mp3' ? 'audio/mpeg' : 'audio/wav';
      return (bytes: bytes, contentType: contentType);
    } finally {
      try {
        await file.delete();
      } on FileSystemException {
        // The temporary file may already have been cleaned up.
      }
    }
  }

  String? _voiceForMessageAt(int? index, String text) {
    final chat = _chat;
    if (chat == null || index == null) return null;
    final messages = chat.messages;
    if (index < 0 || index >= messages.length) return null;
    final msg = messages[index];
    if (msg.displayText.trim() != text.trim()) return null;
    return ttsVoiceForMessage(
      msg,
      groupCast: chat.activeGroup != null ? chat.groupCharacters : null,
      host: chat.activeCharacter,
      sceneGuests: chat.sceneGuestCards,
    );
  }

  Future<String?> transcribe(List<int> bytes, {String? ext}) async {
    if (!_stt.isAvailable || bytes.isEmpty) return null;
    final safeExt = (ext == null || ext.isEmpty) ? 'webm' : ext.replaceAll(RegExp(r'[^a-z0-9]'), '').toLowerCase();
    final tmp = File(p.join(Directory.systemTemp.path, 'fpai_web_stt_${bytes.length}_${bytes.hashCode}.$safeExt'));
    try {
      await tmp.writeAsBytes(bytes, flush: true);
      return await _stt.transcribeAudioFile(tmp.path);
    } finally {
      if (tmp.existsSync()) {
        try {
          await tmp.delete();
        } catch (_) {
          /* no-op */
        }
      }
    }
  }
}
