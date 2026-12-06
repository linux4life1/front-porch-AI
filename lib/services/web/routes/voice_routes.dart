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
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf_router/shelf_router.dart';

import 'package:front_porch_ai/services/web/facade/voice_facade.dart';
import 'package:front_porch_ai/services/web/util/util.dart';

class WebVoiceRoutes {
  WebVoiceRoutes(this._facade, Router router) {
    router.get('/api/voice/status', _status);
    router.post('/api/voice/settings', _settings);
    router.post('/api/voice/onnx/download', _onnxDownload);
    router.post('/api/voice/photo/cancel', _photoCancel);
    router.post('/api/voice/photo/remove', _photoRemove);
    router.post('/api/tts/speak', _speak);
    router.post('/api/voice/zonos/install', _installZonos);
    router.post('/api/stt/transcribe', _transcribe);
  }

  final VoiceFacade _facade;

  shelf.Response _status(shelf.Request r) => JsonResponse.ok(_facade.status());

  Future<shelf.Response> _settings(shelf.Request r) async {
    Map<String, dynamic> body;
    try {
      body = await RequestBody.readJsonMap(r);
    } catch (_) {
      body = const {};
    }
    return JsonResponse.ok(await _facade.apply(body));
  }

  shelf.Response _onnxDownload(shelf.Request r) {
    if (!_facade.media.startOnnxDownload()) {
      return JsonResponse.error(503, 'The expression model is not available');
    }
    return JsonResponse.ok(_facade.status());
  }

  shelf.Response _photoCancel(shelf.Request r) {
    if (!_facade.media.cancelPhotoDownload()) {
      return JsonResponse.error(503, 'Photo understanding is not available');
    }
    return JsonResponse.ok(_facade.status());
  }

  Future<shelf.Response> _photoRemove(shelf.Request r) async {
    final removed = await _facade.media.removePhotoHelper();
    if (removed == null) {
      return JsonResponse.error(409, 'A photo is being described right now');
    }
    if (!removed) {
      return JsonResponse.error(503, 'Photo understanding is not available');
    }
    return JsonResponse.ok(_facade.status());
  }

  shelf.Response _installZonos(shelf.Request r) =>
      _facade.installZonos() ? JsonResponse.ok(_facade.status()) : JsonResponse.error(503, 'ZONOS3 is unavailable on this host');

  Future<shelf.Response> _streamZonos(String text, String? ref, String? voice) async {
    if (!_facade.canStreamZonos || !await _facade.zonosReady) {
      return JsonResponse.error(503, 'Enable ZONOS3 and install the verified model pack on the host.');
    }
    final rate = _facade.zonosRate;
    final Stream<List<int>> pcm;
    try {
      pcm = _facade.zonosSpeech(text, speechRef: ref, voiceKey: voice);
    } on StateError catch (error) {
      return JsonResponse.error(409, error.message);
    }
    final input = StreamIterator(pcm);
    try {
      if (!await input.moveNext()) {
        await input.cancel();
        return JsonResponse.error(422, 'No audio was generated');
      }
    } on FormatException catch (error) {
      await input.cancel();
      return JsonResponse.badRequest(error.message);
    } on StateError catch (error) {
      await input.cancel();
      return JsonResponse.error(503, error.message);
    }
    Stream<List<int>> body() async* {
      try {
        do {
          yield input.current;
        } while (await input.moveNext());
      } finally {
        await input.cancel();
      }
    }

    return shelf.Response.ok(body(), headers: {'Content-Type': 'application/x-front-porch-pcm', 'X-Sample-Rate': '$rate', 'Cache-Control': 'no-store'});
  }

  Future<shelf.Response> _speak(shelf.Request r) async {
    Map<String, dynamic> body;
    try {
      body = await RequestBody.readJsonMap(r);
    } catch (_) {
      body = const {};
    }
    final text = body['text']?.toString() ?? '';
    if (text.trim().isEmpty) return JsonResponse.badRequest('text is required');
    final voiceKey = body['voiceKey']?.toString();
    final index = body['messageIndex'];
    if (_facade.usesZonos && (r.headers['accept'] ?? '').contains('application/x-front-porch-pcm')) {
      final ref = body['speechRef'];
      if (ref is! String && index != null) {
        return JsonResponse.error(409, 'Refresh the chat before playing this message.');
      }
      return _streamZonos(text, ref is String ? ref : null, voiceKey);
    }
    final audio = await _facade.speak(text, voiceKey: voiceKey, messageIndex: index is int ? index : null);
    if (audio == null) {
      return JsonResponse.error(503, 'TTS is off or produced no audio');
    }
    return shelf.Response.ok(audio.bytes, headers: {'Content-Type': audio.contentType, 'Cache-Control': 'no-store'});
  }

  Future<shelf.Response> _transcribe(shelf.Request r) async {
    final List<int> bytes;
    try {
      bytes = await RequestBody.readBytes(r, maxBytes: RequestBody.uploadMaxBytes);
    } on BodyTooLarge {
      return JsonResponse.error(413, 'Audio file too large');
    }
    if (bytes.isEmpty) return JsonResponse.badRequest('audio body is required');
    final ext = r.url.queryParameters['ext'];
    final text = await _facade.transcribe(bytes, ext: ext);
    if (text == null || text.isEmpty) {
      return JsonResponse.error(422, 'No speech detected or STT unavailable');
    }
    return JsonResponse.ok({'text': text});
  }
}
