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

import '../../../database/character_voice_receipts.dart' show CharacterVoiceActivationConflict;

import '../../character_store/character_editor_write.dart';
import '../../tts/voice_creation/voice_creation.dart';
import 'voice_creation_routes.dart';

import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf_router/shelf_router.dart';

import 'package:front_porch_ai/services/web/facade/group_facade.dart';
import 'package:front_porch_ai/services/web/util/util.dart';

class WebGroupRoutes {
  WebGroupRoutes(this._facade, Router router, {required ThumbnailCache thumbnails, VoiceCreation? voiceCreation})
    : _thumbs = thumbnails,
      _voiceCreation = voiceCreation {
    router.get('/api/groups', _list);
    router.post('/api/groups', _create);
    router.get('/api/groups/<id>/members/<memberId>/avatar', _avatar);
    router.get('/api/groups/<id>/members/<memberId>/library', _memberLibrary);
    router.get('/api/groups/<id>/members/<memberId>/detail', _memberDetail);
    router.post('/api/groups/<id>/members/<memberId>', _memberUpdate);
    router.get('/api/groups/<id>/export.png', _export);
    router.post('/api/groups/<id>/extract', _extract);
    router.post('/api/groups/<id>/delete', _delete);
    router.post('/api/groups/<id>/duplicate', _duplicate);
    router.post('/api/groups/<id>/settings', _settings);
    router.get('/api/groups/<id>/detail', _detail);
    router.get('/api/groups/<id>/stats', _stats);
    router.post('/api/groups/<id>/cast', _cast);
    router.get('/api/groups/<id>/worlds', _worlds);
    router.get('/api/groups/<id>/new-chats', _newChats);
    router.post('/api/groups/<id>/new-chats', _setNewChats);
    router.post('/api/groups/draft/scenario', (shelf.Request r) => _draft(r, false));
    router.post('/api/groups/draft/first-message', (shelf.Request r) => _draft(r, true));
  }

  final GroupFacade _facade;
  final ThumbnailCache _thumbs;
  final VoiceCreation? _voiceCreation;

  Future<shelf.Response> _list(shelf.Request request) async => JsonResponse.ok({'groups': await _facade.list()});

  Future<shelf.Response> _draft(shelf.Request request, bool firstMessage) async {
    final opening = _facade.opening;
    if (opening == null) {
      return JsonResponse.error(503, 'No model provider is set up.');
    }
    Map<String, dynamic> body;
    try {
      body = await RequestBody.readJsonMap(request);
    } catch (_) {
      return JsonResponse.badRequest('Invalid JSON');
    }
    final r = await opening.generate(body, firstMessage: firstMessage);
    if (r.error != null) return JsonResponse.error(r.status, r.error!);
    return JsonResponse.ok({'text': r.text ?? ''});
  }

  shelf.Response _worlds(shelf.Request request, String id) {
    final worlds = _facade.worldsOf(id);
    if (worlds == null) return JsonResponse.error(404, 'Group not found');
    return JsonResponse.ok(worlds);
  }

  Future<shelf.Response> _create(shelf.Request request) async {
    Map<String, dynamic> body;
    try {
      body = await RequestBody.readJsonMap(request);
    } catch (_) {
      return JsonResponse.badRequest('Invalid JSON');
    }
    final Map<String, dynamic>? result;
    try {
      result = await _facade.createGroup(body);
    } on FormatException catch (error) {
      return JsonResponse.badRequest(error.message);
    }
    if (result == null) {
      return JsonResponse.badRequest('A group needs a name and at least 2 members');
    }
    return JsonResponse.ok(result);
  }

  Future<shelf.Response> _delete(shelf.Request request, String id) async {
    try {
      final ok = await _facade.delete(id);
      if (!ok) return JsonResponse.error(404, 'Group not found');
      return JsonResponse.ok({'status': 'deleted'});
    } on CharacterVoiceActivationConflict catch (error) {
      return JsonResponse.error(409, error.message);
    }
  }

  Future<shelf.Response> _detail(shelf.Request request, String id) async {
    final d = await _facade.editor.detail(id);
    if (d == null) return JsonResponse.error(404, 'Group not found');
    return JsonResponse.ok(d);
  }

  Future<shelf.Response> _stats(shelf.Request request, String id) async {
    final d = await _facade.editor.stats(id);
    if (d == null) return JsonResponse.error(404, 'Group not found');
    return JsonResponse.ok(d);
  }

  Future<shelf.Response> _cast(shelf.Request request, String id) async {
    Map<String, dynamic> body;
    try {
      body = await RequestBody.readJsonMap(request);
    } catch (_) {
      return JsonResponse.badRequest('Invalid JSON body');
    }
    try {
      final d = await _facade.editor.cast(id, body);
      if (d == null) return JsonResponse.badRequest('That cast change could not be made');
      return JsonResponse.ok(d);
    } on CharacterVoiceActivationConflict catch (error) {
      return JsonResponse.error(409, error.message);
    }
  }

  Future<shelf.Response> _settings(shelf.Request request, String id) async {
    Map<String, dynamic> body;
    try {
      body = await RequestBody.readJsonMap(request);
    } catch (_) {
      return JsonResponse.badRequest('Invalid JSON body');
    }
    final ok = await _facade.updateSettings(id, body);
    if (!ok) return JsonResponse.error(404, 'Group not found');
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _memberDetail(shelf.Request request, String id, String memberId) async {
    final detail = await _facade.memberEdit?.detail(id, memberId);
    if (detail == null) return JsonResponse.error(404, 'Member not found');
    return JsonResponse.ok(detail);
  }

  Future<shelf.Response> _memberUpdate(shelf.Request request, String id, String memberId) async {
    Map<String, dynamic> body;
    try {
      body = await RequestBody.readJsonMap(request);
    } catch (_) {
      return JsonResponse.badRequest('Invalid JSON body');
    }
    final edit = _facade.memberEdit;
    if (edit == null) return JsonResponse.error(404, 'Member not found');
    try {
      return await serializeCharacterEditorWrite('member:$memberId', () async {
        final generated = body['voiceCreation'] != null;
        final ok = await saveWithVoiceCreation<bool>(
          _voiceCreation,
          request,
          body,
          'member:$id:$memberId',
          () async {
            if (generated || body.containsKey('ttsVoice') || body.containsKey('expectedFields')) {
              final existing = await edit.detail(id, memberId);
              if (existing == null) return false;
              if (generated || body.containsKey('ttsVoice')) {
                await checkExpectedVoice(_voiceCreation, body, existing['ttsVoice'], generated: generated);
              }
              checkExpectedCardFields(body, existing);
            }
            return edit.update(id, memberId, body);
          },
          saved: (ok) => ok,
          replay: (_) => true,
        );
        if (!ok) {
          return JsonResponse.error(404, 'Member not found');
        }
        return JsonResponse.ok(await edit.detail(id, memberId) ?? const {});
      });
    } on FormatException catch (error) {
      return JsonResponse.badRequest(error.message);
    } on CardEditConflict catch (error) {
      return JsonResponse.error(409, error.message, extra: {'conflictField': error.field});
    } on StateError catch (error) {
      return JsonResponse.error(409, error.message);
    }
  }

  Future<shelf.Response> _newChats(shelf.Request request, String id) async {
    final state = await _facade.newChats.stateOf(id);
    if (state == null) return JsonResponse.error(404, 'Group not found');
    return JsonResponse.ok(state);
  }

  Future<shelf.Response> _setNewChats(shelf.Request request, String id) async {
    Map<String, dynamic> body;
    try {
      body = await RequestBody.readJsonMap(request);
    } catch (_) {
      return JsonResponse.badRequest('Invalid JSON body');
    }
    if (!await _facade.newChats.update(id, body)) {
      return JsonResponse.error(404, 'Group not found');
    }
    final state = await _facade.newChats.stateOf(id);
    return JsonResponse.ok(state ?? const {});
  }

  Future<shelf.Response> _export(shelf.Request request, String id) async {
    final result = await _facade.exportGroupCardBytes(id);
    if (result == null) return shelf.Response.notFound('Group not found');
    final stem = (result['name'] as String).replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final name = stem.isEmpty ? 'group' : stem;
    return shelf.Response.ok(
      result['bytes'] as List<int>,
      headers: {'Content-Type': 'image/png', 'Content-Disposition': 'attachment; filename="$name.group.png"', 'Cache-Control': 'no-store'},
    );
  }

  Future<shelf.Response> _extract(shelf.Request request, String id) async {
    final extracted = await _facade.extractMembers(id);
    if (extracted == null) return JsonResponse.error(404, 'Group not found');
    return JsonResponse.ok({'extracted': extracted});
  }

  Future<shelf.Response> _avatar(shelf.Request request, String id, String memberId) async =>
      _thumbs.serve(request, await _facade.memberAvatarFile(id, memberId));

  Future<shelf.Response> _memberLibrary(shelf.Request request, String id, String memberId) async {
    final lib = await _facade.memberLibrary(id, memberId);
    if (lib == null) {
      return JsonResponse.error(404, 'No library character for this member');
    }
    return JsonResponse.ok(lib);
  }

  Future<shelf.Response> _duplicate(shelf.Request request, String id) async {
    final copy = await _facade.duplicate(id);
    if (copy == null) return JsonResponse.error(404, 'Group not found');
    return JsonResponse.ok(copy);
  }
}
