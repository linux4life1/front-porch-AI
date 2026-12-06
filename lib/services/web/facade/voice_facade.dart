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
import 'package:front_porch_ai/models/chat_message.dart';
import 'package:front_porch_ai/models/zonos_accent.dart';
import 'chat/message_speech_ref.dart';

import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/caption/local_caption_service.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/facade/voice/voice_media_wire.dart';

typedef AudioPayload = ({Uint8List bytes, String contentType});

class VoiceFacade {
  VoiceFacade(this._tts, this._stt, this._storage, {ChatService? chat, ExpressionClassifierService? expressions, LocalCaptionService? caption})
    : _chat = chat,
      media = VoiceMediaWire(_storage, expressions: expressions, caption: caption);

  final TtsService _tts;
  final SttService _stt;
  final StorageService _storage;
  final ChatService? _chat;

  final VoiceMediaWire media;

  Map<String, dynamic> status() => {
    'zonosSupported': _tts.supportsZonos,
    'zonosPackPresent': _tts.hasZonosPack,
    'zonosSteeringReady': ?_tts.zonosSteeringReady,
    'zonosInstalling': _tts.usesZonos && _tts.isDownloadingModel,
    'zonosInstallProgress': _tts.usesZonos ? _tts.modelDownloadProgress : 0,
    'zonosError': _tts.usesZonos ? _tts.lastError : null,
    'ttsEnabled': _storage.ttsSettings.ttsEnabled,
    'ttsEngine': _storage.ttsSettings.ttsEngine,
    'sttEnabled': _storage.sttSettings.sttEnabled,
    'sttAvailable': _stt.isAvailable,
    'globalVoice': _storage.ttsSettings.ttsVoiceModel,
    'voices': _tts.activeVoices.map((v) => {'id': v.id, 'name': v.name, 'gender': v.gender, 'language': v.language}).toList(),
    ...media.read(),
  };

  Future<Map<String, dynamic>> apply(Map<String, dynamic> body) async {
    final tts = body['ttsEnabled'];
    if (tts is bool) await _tts.setEnabled(tts);
    final useZonos = body['useZonos'];
    if (useZonos == true && _tts.supportsZonos) {
      await _tts.selectEngine('zonos3');
    } else if (useZonos == false && _tts.usesZonos) {
      await _tts.selectEngine(_storage.ttsSettings.previousNonZonosEngine);
    }
    final voice = body['zonosGlobalVoice'];
    if (_tts.usesZonos && voice is String && (voice.isEmpty || _tts.activeVoices.any((v) => v.id == voice))) {
      await _storage.ttsSettings.setTtsVoiceModel(voice);
    }
    final stt = body['sttEnabled'];
    if (stt is bool) await _storage.sttSettings.setSttEnabled(stt);
    await media.write(body);
    return status();
  }

  bool get usesZonos => _tts.usesZonos;
  bool get canStreamZonos => _tts.canStreamZonos;
  Future<bool> get zonosReady => _tts.zonosReady;
  int get zonosRate => _tts.zonosRate;

  Future<Map<String, dynamic>?> importZonosVoice(String name, Uint8List bytes) async {
    final voice = await _tts.importZonosVoice(name, bytes);
    return voice == null ? null : {'id': voice.id, 'name': voice.name, 'status': status()};
  }

  bool installZonos() {
    if (!_tts.usesZonos || !_tts.supportsZonos) return false;
    _tts.clearError();
    unawaited(_tts.downloadModel());
    return true;
  }

  Stream<Uint8List> zonosSpeech(String text, {String? speechRef, String? voiceKey, required int rate}) {
    final speaker = speechRef == null ? null : _zonosSpeaker(text, speechRef);
    return _tts.streamZonos(
      text,
      voiceKey: speechRef == null ? voiceKey : speaker?.ttsVoice,
      accent: speaker?.zonosAccent,
      rate: rate,
      isCurrent: speechRef == null ? null : () => _messageForSpeech(text, speechRef) != null,
    );
  }

  Stream<Uint8List> zonosPreview(String? voice, ZonosAccent? accent, int rate) =>
      _tts.streamZonos(zonosPreviewLine, voiceKey: voice, accent: accent, rate: rate);

  Future<AudioPayload?> zonosWavPreview(String? voice, ZonosAccent? accent) async =>
      _readAudio(await _tts.generateZonosAudioFile(zonosPreviewLine, voiceKey: voice, accent: accent));

  ChatMessage? _messageForSpeech(String text, String ref) {
    final chat = _chat;
    if (chat == null) return null;
    for (final message in chat.messages) {
      if (messageSpeechRef(chat.currentSessionId, message) == ref && message.displayText.trim() == text.trim()) return message;
    }
    return null;
  }

  CharacterCard? _zonosSpeaker(String text, String ref) {
    final chat = _chat;
    final message = _messageForSpeech(text, ref);
    if (chat == null || message == null) throw StateError('The conversation changed. Refresh the chat before playing this message.');
    return zonosSpeakerForMessage(
      message,
      groupCast: chat.activeGroup != null ? chat.groupCharacters : null,
      host: chat.activeCharacter,
      sceneGuests: chat.sceneGuestCards,
    );
  }

  Future<AudioPayload?> speak(String text, {String? voiceKey, int? messageIndex, String? speechRef}) async {
    if (!_storage.ttsSettings.ttsEnabled || text.trim().isEmpty) return null;
    final speaker = usesZonos && speechRef != null ? _zonosSpeaker(text, speechRef) : null;
    final voice = (voiceKey != null && voiceKey.isNotEmpty) ? voiceKey : _voiceForMessageAt(messageIndex, text);
    final file = usesZonos
        ? await _tts.generateZonosAudioFile(
            text,
            voiceKey: speechRef == null ? voiceKey : speaker?.ttsVoice,
            accent: speaker?.zonosAccent,
            isCurrent: speechRef == null ? null : () => _messageForSpeech(text, speechRef) != null,
          )
        : await _tts.generateAudioFile(text, voiceKey: voice);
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
