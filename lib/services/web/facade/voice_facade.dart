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
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/caption/local_caption_service.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/facade/voice/voice_media_wire.dart';

typedef AudioPayload = ({Uint8List bytes, String contentType});

class VoiceFacade {
  VoiceFacade(
    this._tts,
    this._stt,
    this._storage, {
    ChatService? chat,
    ExpressionClassifierService? expressions,
    LocalCaptionService? caption,
  }) : _chat = chat,
       media = VoiceMediaWire(_storage, expressions: expressions, caption: caption);

  final TtsService _tts;
  final SttService _stt;
  final StorageService _storage;
  final ChatService? _chat;

  final VoiceMediaWire media;

  Map<String, dynamic> status() => {
    'ttsEnabled': _storage.ttsSettings.ttsEnabled,
    'ttsEngine': _storage.ttsSettings.ttsEngine,
    'sttEnabled': _storage.sttSettings.sttEnabled,
    'sttAvailable': _stt.isAvailable,
    'globalVoice': _storage.ttsSettings.ttsVoiceModel,
    'voices': _tts.activeVoices
        .map((v) => {'id': v.id, 'name': v.name, 'gender': v.gender, 'language': v.language})
        .toList(),
    ...media.read(),
  };

  Future<Map<String, dynamic>> apply(Map<String, dynamic> body) async {
    final tts = body['ttsEnabled'];
    if (tts is bool) await _storage.ttsSettings.setTtsEnabled(tts);
    final stt = body['sttEnabled'];
    if (stt is bool) await _storage.sttSettings.setSttEnabled(stt);
    await media.write(body);
    return status();
  }

  Future<AudioPayload?> speak(String text, {String? voiceKey, int? messageIndex}) async {
    if (!_storage.ttsSettings.ttsEnabled || text.trim().isEmpty) return null;
    final voice = (voiceKey != null && voiceKey.isNotEmpty) ? voiceKey : _voiceForMessageAt(messageIndex, text);
    final file = await _tts.generateAudioFile(text, voiceKey: voice);
    if (file == null || !file.existsSync()) return null;
    final bytes = await file.readAsBytes();
    final contentType = p.extension(file.path).toLowerCase() == '.mp3' ? 'audio/mpeg' : 'audio/wav';
    return (bytes: bytes, contentType: contentType);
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
        } catch (_) { /* no-op */ }
      }
    }
  }
}
