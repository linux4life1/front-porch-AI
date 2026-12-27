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

import 'dart:convert';
import 'package:front_porch_ai/models/zonos_accent.dart';
import 'dart:typed_data';

import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf_router/shelf_router.dart';

import 'package:front_porch_ai/services/tts/zonos_voice_catalog.dart';
import 'package:front_porch_ai/services/tts/zonos_engine.dart' show ZonosSpeechCancelled;
import 'package:front_porch_ai/services/web/facade/voice_facade.dart';
import 'package:front_porch_ai/services/web/facade/character/character_card_edits.dart';
import 'package:front_porch_ai/services/web/routes/voice_creation_routes.dart' show canManageVoiceDownloads, voiceCreatorSameOrigin;
import 'package:front_porch_ai/services/web/util/util.dart';

class WebVoiceRoutes {
  WebVoiceRoutes(this._facade, Router router) {
    router.post('/api/voice/cast', _cast);
    router.get('/api/voice/status', _status);
    router.post('/api/voice/settings', _settings);
    router.post('/api/voice/onnx/download', _onnxDownload);
    router.post('/api/voice/photo/cancel', _photoCancel);
    router.post('/api/voice/photo/remove', _photoRemove);
    router.post('/api/tts/speak', _speak);
    router.post('/api/voice/zonos/install', _installZonos);
    router.post('/api/voice/zonos/preview', _preview);
    router.post('/api/voice/zonos/import', _importZonos);
    router.post('/api/stt/transcribe', _transcribe);
  }

  final VoiceFacade _facade;

  Future<shelf.Response> _cast(shelf.Request request) async {
    if (!voiceCreatorSameOrigin(request)) return JsonResponse.error(403, 'Open Cast voices on this host.');
    try {
      final data = await RequestBody.readJsonMap(request, maxBytes: 384 * 1024);
      return JsonResponse.ok(await _facade.castVoices(data), extraHeaders: const {'Cache-Control': 'no-store'});
    } on BodyTooLarge {
      return JsonResponse.error(413, 'The cast or message is too large.');
    } on FormatException catch (e) {
      return JsonResponse.badRequest(e.message);
    } on StateError catch (e) {
      return JsonResponse.error(409, e.message);
    }
  }

  Future<shelf.Response> _status(shelf.Request r) async => JsonResponse.ok({...await _facade.checkedStatus(), 'canImportVoice': canManageVoiceDownloads(r)});

  Future<shelf.Response> _settings(shelf.Request r) async {
    Map<String, dynamic> body;
    try {
      body = await RequestBody.readJsonMap(r);
    } catch (_) {
      body = const {};
    }
    try {
      return JsonResponse.ok(await _facade.apply(body));
    } on StateError catch (error) {
      return JsonResponse.error(409, error.message);
    }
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

  Future<shelf.Response> _installZonos(shelf.Request r) async {
    if (!voiceCreatorSameOrigin(r)) {
      return JsonResponse.error(403, 'Download models from this host’s settings.');
    }
    if (!canManageVoiceDownloads(r)) {
      return JsonResponse.error(403, 'Only the host owner can download models.');
    }
    return _facade.installZonos() ? JsonResponse.ok(_facade.status()) : JsonResponse.error(503, 'ZONOS3 is unavailable on this host');
  }

  Future<shelf.Response> _streamZonos(String text, String? ref, String? voice, String? castRef, ZonosAccent? previewAccent) async {
    if (!_facade.canStreamZonos || !await _facade.zonosReady) {
      return JsonResponse.error(503, 'Enable ZONOS3 and install the verified model pack on the host.');
    }
    final rate = _facade.zonosRate;
    final Stream<List<int>> pcm;
    try {
      pcm = _facade.zonosSpeech(text, speechRef: ref, voiceKey: voice, rate: rate, castRef: castRef, previewAccent: previewAccent);
    } on StateError catch (error) {
      return JsonResponse.error(409, error.message);
    }
    return _pcmResponse(pcm, rate);
  }

  Future<shelf.Response> _importZonos(shelf.Request request) async {
    if (!voiceCreatorSameOrigin(request) || !canManageVoiceDownloads(request)) {
      return JsonResponse.error(403, 'Only the host owner can import voices.');
    }
    if (!_facade.canStreamZonos) return JsonResponse.error(503, 'Enable ZONOS3 and install the model pack on the host.');
    final name = request.url.queryParameters['filename'] ?? '';
    if (!name.toLowerCase().endsWith('.wav') || name.contains('/') || name.contains(r'\')) {
      return JsonResponse.badRequest('Choose a WAV reference');
    }
    try {
      final bytes = await RequestBody.readBytes(request, maxBytes: zonosReferenceMaxBytes);
      final voice = await _facade.importZonosVoice(name.substring(0, name.length - 4), Uint8List.fromList(bytes));
      if (voice == null) return JsonResponse.error(409, 'The voice import was interrupted');
      return JsonResponse.ok({
        ...voice,
        'status': {..._facade.status(), 'canImportVoice': true},
      });
    } on BodyTooLarge {
      return JsonResponse.error(413, 'Choose a WAV reference under 6 MB');
    } on FormatException catch (error) {
      return JsonResponse.badRequest(error.message);
    } on StateError catch (error) {
      return JsonResponse.error(503, error.message);
    }
  }

  Future<shelf.Response> _preview(shelf.Request r) async {
    try {
      final body = await RequestBody.readJsonMap(r);
      final accent = validateZonosAccent(body);
      if (!_facade.canStreamZonos || !await _facade.zonosReady) {
        return JsonResponse.error(503, 'Enable ZONOS3 and install the verified model pack on the host.');
      }
      final voice = body['voiceKey'];
      if (voice != null && voice is! String) return JsonResponse.badRequest('Invalid voice');
      if (_wantsPcm(r)) {
        final rate = _facade.zonosRate;
        return _pcmResponse(_facade.zonosPreview(voice as String?, accent, rate, expression: body['expression'] == true), rate);
      }
      return _audioResponse(await _facade.zonosWavPreview(voice as String?, accent, expression: body['expression'] == true));
    } on FormatException catch (error) {
      return JsonResponse.badRequest(error.message);
    }
  }

  bool _wantsPcm(shelf.Request r) => (r.headers['accept'] ?? '').contains('application/x-front-porch-pcm');

  shelf.Response _pcmResponse(Stream<List<int>> pcm, int rate) => shelf.Response.ok(
    _pcmUntilStopped(pcm),
    headers: {'Content-Type': 'application/x-front-porch-pcm', 'X-Sample-Rate': '$rate', 'Cache-Control': 'no-store'},
  );

  Stream<List<int>> _pcmUntilStopped(Stream<List<int>> pcm) async* {
    try {
      await for (final chunk in pcm) {
        yield chunk;
      }
    } on ZonosSpeechCancelled {
      // The response headers are already sent. A superseded turn ends its
      // PCM stream normally and the new request owns the renderer.
    }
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
    if (_facade.usesZonos && (utf8.encode(text).length > 8192 || text.contains('\u0000'))) {
      return JsonResponse.badRequest('ZONOS3 needs speech text within 8 KB');
    }
    final voiceKey = body['voiceKey']?.toString();
    final index = body['messageIndex'];
    final ref = body['speechRef'];
    if (ref != null && ref is! String) return JsonResponse.badRequest('Invalid speech reference');
    final AudioPayload? audio;
    String? warning;
    try {
      final castRef = body['castRef'];
      if (castRef != null && (castRef is! String || !_facade.currentCast(castRef))) return JsonResponse.error(409, 'The reply changed.');
      if (body['castPart'] == true && !_facade.audible(text)) return shelf.Response(204);
      final previewAccent = body['castPart'] == true && ref == null && castRef == null ? validateZonosAccent(body) : null;
      final messageIndex = index is int ? index : null;
      warning = await _facade.playbackWarning(text, ref as String?, voiceKey, messageIndex: messageIndex);
      if (_facade.usesZonos && _wantsPcm(r)) return _withWarning(await _streamZonos(text, ref, voiceKey, castRef as String?, previewAccent), warning);
      audio = await _facade.speak(text, voiceKey: voiceKey, messageIndex: messageIndex, speechRef: ref, castRef: castRef as String?, previewAccent: previewAccent);
    } on FormatException catch (error) {
      return JsonResponse.badRequest(error.message);
    } on StateError catch (error) {
      return JsonResponse.error(409, error.message);
    }
    return _withWarning(_audioResponse(audio), warning);
  }

  shelf.Response _withWarning(shelf.Response response, String? warning) =>
      warning == null ? response : response.change(headers: {'X-Voice-Warning': Uri.encodeComponent(warning)});

  shelf.Response _audioResponse(AudioPayload? audio) {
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
