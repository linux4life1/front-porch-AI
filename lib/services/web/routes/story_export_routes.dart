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
import 'dart:typed_data';

import 'package:front_porch_ai/services/story/story_audio.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf_router/shelf_router.dart';

import 'package:front_porch_ai/services/web/facade/story_export_facade.dart';
import 'package:front_porch_ai/services/web/util/util.dart';

class WebStoryExportRoutes {
  WebStoryExportRoutes(this._facade, Router router) {
    router.get('/api/stories/<id>/ebook', _ebook);
    router.post('/api/stories/<id>/audiobook', _startAudiobook);
    router.get('/api/stories/<id>/audiobook', _downloadAudiobook);
    router.get('/api/stories/<id>/audiobook/status', _audiobookStatus);
    router.post('/api/stories/<id>/audiobook/cancel', _cancelAudiobook);
    router.post('/api/stories/<id>/narrate', _narrate);
    router.post('/api/stories/<id>/narrate/cancel/<token>', (shelf.Request r, String id, String token) {
      _requests.remove((id, token));
      return JsonResponse.ok({'status': 'cancelled'});
    });
  }

  final StoryExportFacade _facade;
  final _requests = <(String, String), Object>{};

  Future<shelf.Response> _ebook(shelf.Request r, String id) async {
    final bytes = await _facade.epub(id);
    if (bytes == null) {
      return JsonResponse.error(404, 'Story not found or has no content');
    }
    return shelf.Response.ok(
      bytes,
      headers: {'Content-Type': 'application/epub+zip', 'Content-Disposition': 'attachment; filename="story.epub"', 'Cache-Control': 'no-store'},
    );
  }

  Future<shelf.Response> _startAudiobook(shelf.Request r, String id) async {
    if (!_facade.ttsAvailable) {
      return JsonResponse.error(503, 'TTS is off — enable it to make audio');
    }
    final ok = await _facade.startAudiobook(id);
    if (!ok) {
      return JsonResponse.error(409, 'Unknown story or an audiobook is already compiling');
    }
    return JsonResponse.ok({'status': 'started'});
  }

  shelf.Response _audiobookStatus(shelf.Request r, String id) => JsonResponse.ok(_facade.audiobookStatus(id));

  shelf.Response _cancelAudiobook(shelf.Request r, String id) {
    _facade.cancelAudiobook(id);
    return JsonResponse.ok({'status': 'cancelled'});
  }

  Future<shelf.Response> _downloadAudiobook(shelf.Request r, String id) async {
    final file = _facade.audiobookFile(id);
    if (file == null) {
      return JsonResponse.error(404, 'Audiobook not ready');
    }
    return shelf.Response.ok(
      file.openRead(),
      headers: {
        'Content-Length': '${await file.length()}',
        'Content-Type': 'audio/wav',
        'Content-Disposition': 'attachment; filename="audiobook.wav"',
        'Cache-Control': 'no-store',
      },
    );
  }

  Future<shelf.Response> _narrate(shelf.Request r, String id) async {
    if (!_facade.ttsAvailable) {
      return JsonResponse.error(503, 'TTS is off — enable it to read aloud');
    }
    Map<String, dynamic> body;
    try {
      body = await RequestBody.readJsonMap(r);
    } catch (_) {
      body = const {};
    }
    final actIndex = body['actIndex'] is int ? body['actIndex'] as int : -1;
    final sceneIndex = body['sceneIndex'] is int ? body['sceneIndex'] as int : -1;
    final token = body['requestId'];
    final key = token is String && token.isNotEmpty && token.length <= 80 ? (id, token) : null;
    final owner = Object();
    if (key != null) _requests[key] = owner;
    bool cancelled() => key != null && _requests[key] != owner;
    final StoryAudio? clip;
    try {
      clip = await _facade.narrateScene(
        id,
        actIndex,
        sceneIndex,
        scroll: body['scroll'] == true,
        incremental: body['timed'] == true && body['incremental'] == true,
        from: body['from'] is int ? body['from'] as int : 0,
        cancelled: cancelled,
      );
      if (cancelled()) {
        if (clip != null) await discardStoryAudio(clip.file);
        return shelf.Response(204);
      }
    } catch (_) {
      if (cancelled()) return shelf.Response(204);
      return JsonResponse.error(503, 'Unable to render narration. Check the selected voice and whether another speech job is running.');
    } finally {
      if (key != null && !cancelled()) _requests.remove(key);
    }
    if (clip == null && body['incremental'] == true && _facade.quotedOnly) return shelf.Response(204);
    if (clip == null) return JsonResponse.error(404, 'No speech could be generated for that scene.');
    final audio = clip;
    final timed = body['timed'] == true;
    final type = audio.file.path.endsWith('.mp3') ? 'audio/mpeg' : 'audio/wav';
    Stream<List<int>> response() async* {
      try {
        // Opt-in framing keeps legacy WAV clients working. Offsets use
        // UTF-16 code units on both Dart and browser text ranges.
        if (timed) {
          final meta = utf8.encode(
            jsonEncode({
              'type': type,
              if (audio.next != null) 'next': audio.next,
              'cues': [
                for (final c in audio.cues) [c.ms, c.start, c.end],
              ],
            }),
          );
          yield (ByteData(4)..setUint32(0, meta.length)).buffer.asUint8List();
          yield meta;
        }
        yield* audio.file.openRead();
      } finally {
        await discardStoryAudio(audio.file);
      }
    }

    return shelf.Response.ok(response(), headers: {'Content-Type': timed ? 'application/x-porch-narration' : type, 'Cache-Control': 'no-store'});
  }
}
