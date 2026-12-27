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

import '../../../models/card_mode.dart';
import '../../character_store/bulk_card_type.dart';
import '../../character_store/character_editor_write.dart';
import '../../tts/voice_creation/voice_creation.dart';
import 'voice_creation_routes.dart';

import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf_router/shelf_router.dart';

import 'package:front_porch_ai/database/character_voice_receipts.dart' show CharacterVoiceActivationConflict;
import 'package:front_porch_ai/services/web/facade/character_authoring_facade.dart';
import 'package:front_porch_ai/services/web/facade/character_facade.dart';
import 'package:front_porch_ai/services/web/facade/character_library_facade.dart';
import 'package:front_porch_ai/services/web/util/util.dart';

class WebCharacterRoutes {
  WebCharacterRoutes(this._facade, Router router, {required ThumbnailCache thumbnails, this._authoring, this._library, this._voiceCreation})
    : _thumbs = thumbnails {
    router.get('/api/characters', _list);
    router.get('/api/folders', _folders);
    router.post('/api/folders', _createFolder);
    router.post('/api/folders/<id>/rename', _renameFolder);
    router.post('/api/folders/<id>/delete', _deleteFolder);
    router.post('/api/folders/<id>/delete-deep', _deleteFolderDeep);
    router.post('/api/characters/import', _import);
    router.post('/api/characters/create', _create);
    router.post('/api/characters/opening-preview', _openingPreview);
    router.post('/api/characters/move', _bulkMove);
    router.post('/api/characters/bulk-delete', _bulkDelete);
    router.post('/api/characters/bulk-type', _bulkType);
    router.get('/api/chat/expression-avatar', _expressionAvatar);
    router.get('/api/characters/<id>/avatar', _avatar);
    router.get('/api/characters/<id>/detail', _detail);
    router.get('/api/characters/<id>/stats', _stats);
    router.get('/api/characters/<id>/export.png', _exportPng);
    router.get('/api/characters/<id>/export.json', _exportJson);
    router.get('/api/characters/<id>/avatars', _avatars);
    router.post('/api/characters/<id>/avatars', _addAvatar);
    router.post('/api/characters/<id>/looks', _addLook);
    router.post('/api/characters/<id>/favorite', _setFavorite);
    router.post('/api/characters/<id>/portrait/delete', _deletePortrait);
    router.get('/api/characters/<id>/avatars/<avatarId>/image', _avatarImage);
    router.post('/api/characters/<id>/avatars/<avatarId>/prime', _setPrime);
    router.post('/api/characters/<id>/avatars/<avatarId>/delete', _removeAvatar);
    router.post('/api/characters/<id>/duplicate', _duplicate);
    router.post('/api/characters/<id>/move', _move);
    router.post('/api/characters/<id>/delete', _delete);
    router.post('/api/characters/<id>', _update);
  }

  final CharacterFacade _facade;
  final ThumbnailCache _thumbs;
  final CharacterAuthoringFacade? _authoring;
  final CharacterLibraryFacade? _library;
  final VoiceCreation? _voiceCreation;

  Future<shelf.Response> _openingPreview(shelf.Request request) async {
    try {
      final body = await RequestBody.readJsonMap(request);
      final text = body['text'];
      final name = body['name'];
      if (text is! String || name is! String) {
        return JsonResponse.badRequest('Opening text and name are required');
      }
      return JsonResponse.ok({'text': _facade.openingPreview(text, name)});
    } on FormatException {
      return JsonResponse.badRequest('Invalid JSON body');
    }
  }

  Future<shelf.Response> _import(shelf.Request request) async {
    final filename = request.url.queryParameters['filename'] ?? 'card.png';
    final collision = request.url.queryParameters['collision'] ?? 'keepBoth';
    final replaceId = request.url.queryParameters['replaceId'];
    final persona = request.url.queryParameters['persona'];
    final List<int> bytes;
    try {
      bytes = await RequestBody.readBytes(request, maxBytes: RequestBody.uploadMaxBytes);
    } catch (_) {
      return JsonResponse.error(413, 'File too large');
    }
    if (bytes.isEmpty) return JsonResponse.badRequest('Empty upload');
    final result = await _facade.importBytes(bytes, filename, collision: collision, replaceId: replaceId, persona: persona);
    if (result == null) {
      return JsonResponse.error(422, 'Could not read that character card');
    }
    if (result['status'] == 'name_collision' || result['status'] == 'persona_pick') {
      return JsonResponse.error(409, '${result['status']}', extra: result);
    }
    return JsonResponse.ok(result);
  }

  Future<shelf.Response> _create(shelf.Request request) async {
    Map<String, dynamic> body;
    try {
      body = await RequestBody.readJsonMap(request);
    } catch (_) {
      return JsonResponse.badRequest('Invalid JSON body');
    }
    if ((body['name']?.toString().trim() ?? '').isEmpty) {
      return JsonResponse.badRequest('name is required');
    }
    final Map<String, dynamic>? result;
    try {
      result = await saveWithVoiceCreation(
        _voiceCreation,
        request,
        body,
        'create',
        () => _facade.create(body),
        saved: (result) => result != null,
        replay: (receipt) => {'id': receipt.id, 'name': receipt.name},
      );
    } on FormatException catch (error) {
      return JsonResponse.badRequest(error.message);
    } on StateError catch (error) {
      return JsonResponse.error(409, error.message);
    }
    if (result == null) {
      return JsonResponse.error(422, 'Could not create character');
    }
    return JsonResponse.ok(result);
  }

  Future<shelf.Response> _list(shelf.Request request) async {
    final q = request.url.queryParameters;
    final result = await _facade.list(search: q['search'], folder: q['folder'], sort: q['sort'] ?? 'name', scope: q['scope'] ?? 'currentFolder');
    return JsonResponse.ok(result);
  }

  Future<shelf.Response> _folders(shelf.Request request) async => JsonResponse.ok({'folders': await _facade.folders()});

  Future<shelf.Response> _createFolder(shelf.Request request) async {
    final lib = _library;
    if (lib == null) return JsonResponse.error(503, 'Unavailable');
    Map<String, dynamic> body;
    try {
      body = await RequestBody.readJsonMap(request);
    } catch (_) {
      return JsonResponse.badRequest('Invalid JSON body');
    }
    final name = body['name']?.toString().trim() ?? '';
    if (name.isEmpty) return JsonResponse.badRequest('name is required');
    final result = await lib.createFolder(name, parentId: body['parentId']?.toString());
    if (result == null) {
      return JsonResponse.error(422, 'Could not create folder');
    }
    return JsonResponse.ok(result);
  }

  Future<shelf.Response> _renameFolder(shelf.Request request, String id) async {
    final lib = _library;
    if (lib == null) return JsonResponse.error(503, 'Unavailable');
    Map<String, dynamic> body;
    try {
      body = await RequestBody.readJsonMap(request);
    } catch (_) {
      return JsonResponse.badRequest('Invalid JSON body');
    }
    final name = body['name']?.toString().trim() ?? '';
    if (name.isEmpty) return JsonResponse.badRequest('name is required');
    final ok = await lib.renameFolder(id, name);
    if (!ok) return JsonResponse.error(404, 'Folder not found');
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _deleteFolder(shelf.Request request, String id) async {
    final lib = _library;
    if (lib == null) return JsonResponse.error(503, 'Unavailable');
    final ok = await lib.deleteFolder(id);
    if (!ok) return JsonResponse.error(404, 'Folder not found');
    return JsonResponse.ok({'status': 'deleted'});
  }

  Future<shelf.Response> _deleteFolderDeep(shelf.Request request, String id) async {
    final lib = _library;
    if (lib == null) return JsonResponse.error(503, 'Unavailable');
    final deleted = await lib.deleteFolderWithCharacters(id);
    if (deleted < 0) return JsonResponse.error(404, 'Folder not found');
    return JsonResponse.ok({'status': 'deleted', 'deletedCharacters': deleted});
  }

  Future<shelf.Response> _bulkType(shelf.Request request) async {
    final service = _facade.bulkCardType;
    if (service == null) return JsonResponse.error(503, 'Unavailable');
    Map<String, dynamic> body;
    try {
      body = await RequestBody.readJsonMap(request);
    } catch (_) {
      return JsonResponse.badRequest('Invalid JSON body');
    }
    final type = CardMode.values.asNameMap()[body['cardType']];
    if (type == null || type == CardMode.unsupported) return JsonResponse.badRequest('Choose a supported card type');
    final items = body['targets'];
    if (items is! List || items.isEmpty || items.length > 100) return JsonResponse.badRequest('Select between 1 and 100 cards per request');
    final targets = <CardTarget>{};
    for (final item in items) {
      if (item is! Map) return JsonResponse.badRequest('Invalid card');
      final id = item['id'];
      final group = item['groupId'];
      if (id is! String || id.trim().isEmpty || (group != null && (group is! String || group.trim().isEmpty))) {
        return JsonResponse.badRequest('Invalid card or group ID');
      }
      targets.add((id: id, groupId: group as String?));
    }
    final results = await service.apply(targets, type);
    return JsonResponse.ok({
      'results': [
        for (final result in results) {'name': result.name, 'status': result.status.name},
      ],
    });
  }

  Future<shelf.Response> _bulkDelete(shelf.Request request) async {
    final lib = _library;
    if (lib == null) return JsonResponse.error(503, 'Unavailable');
    Map<String, dynamic> body;
    try {
      body = await RequestBody.readJsonMap(request);
    } catch (_) {
      return JsonResponse.badRequest('Invalid JSON body');
    }
    final ids = body['ids'] is List ? (body['ids'] as List).map((e) => e.toString()).toList() : const <String>[];
    if (ids.isEmpty) return JsonResponse.badRequest('ids is required');
    final deleted = await lib.bulkDelete(ids);
    return JsonResponse.ok({'status': 'deleted', 'deleted': deleted});
  }

  Future<shelf.Response> _duplicate(shelf.Request request, String id) async {
    final lib = _library;
    if (lib == null) return JsonResponse.error(503, 'Unavailable');
    String? newName;
    try {
      final body = await RequestBody.readJsonMap(request);
      final raw = body['newName']?.toString().trim();
      if (raw != null && raw.isNotEmpty) newName = raw;
    } catch (_) {
      /* no-op */
    }
    final result = await lib.duplicate(id, newName: newName);
    if (result == null) return JsonResponse.error(404, 'Character not found');
    return JsonResponse.ok(result);
  }

  Future<shelf.Response> _move(shelf.Request request, String id) async {
    final lib = _library;
    if (lib == null) return JsonResponse.error(503, 'Unavailable');
    Map<String, dynamic> body;
    try {
      body = await RequestBody.readJsonMap(request);
    } catch (_) {
      return JsonResponse.badRequest('Invalid JSON body');
    }
    final ok = await lib.moveToFolder(id, body['folderId']?.toString());
    if (!ok) return JsonResponse.error(404, 'Character or folder not found');
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _bulkMove(shelf.Request request) async {
    final lib = _library;
    if (lib == null) return JsonResponse.error(503, 'Unavailable');
    Map<String, dynamic> body;
    try {
      body = await RequestBody.readJsonMap(request);
    } catch (_) {
      return JsonResponse.badRequest('Invalid JSON body');
    }
    final ids = body['ids'] is List ? (body['ids'] as List).map((e) => e.toString()).toList() : const <String>[];
    if (ids.isEmpty) return JsonResponse.badRequest('ids is required');
    final moved = await lib.bulkMove(ids, body['folderId']?.toString());
    return JsonResponse.ok({'moved': moved});
  }

  Future<shelf.Response> _exportPng(shelf.Request request, String id) async {
    final lib = _library;
    if (lib == null) return shelf.Response.notFound('Unavailable');
    final out = await lib.exportPng(id);
    if (out == null) return shelf.Response.notFound('Character not found');
    return shelf.Response.ok(out.bytes, headers: {'Content-Type': 'image/png', 'Content-Disposition': 'attachment; filename="${out.filename}"'});
  }

  Future<shelf.Response> _exportJson(shelf.Request request, String id) async {
    final lib = _library;
    if (lib == null) return shelf.Response.notFound('Unavailable');
    final out = await lib.exportJson(id);
    if (out == null) return shelf.Response.notFound('Character not found');
    return shelf.Response.ok(
      out.json,
      headers: {'Content-Type': 'application/json; charset=utf-8', 'Content-Disposition': 'attachment; filename="${out.filename}"'},
    );
  }

  shelf.Response _expressionAvatar(shelf.Request request) {
    final file = _facade.activeExpressionAvatarFile(participantId: request.url.queryParameters['participant']);
    if (file == null) return shelf.Response.notFound('No expression avatar');
    return shelf.Response.ok(file.readAsBytesSync(), headers: {'Content-Type': 'image/png', 'Cache-Control': 'private, max-age=60'});
  }

  Future<shelf.Response> _avatar(shelf.Request request, String id) async => _thumbs.serve(request, await _facade.avatarFile(id));

  Future<shelf.Response> _detail(shelf.Request request, String id) async {
    final detail = await _facade.detail(id);
    if (detail == null) return JsonResponse.error(404, 'Character not found');
    return JsonResponse.ok(detail);
  }

  Future<shelf.Response> _stats(shelf.Request request, String id) async {
    final stats = await _facade.stats(id);
    if (stats == null) return JsonResponse.error(404, 'Character not found');
    return JsonResponse.ok(stats);
  }

  Future<shelf.Response> _update(shelf.Request request, String id) async {
    Map<String, dynamic> body;
    try {
      body = await RequestBody.readJsonMap(request);
    } catch (_) {
      return JsonResponse.badRequest('Invalid JSON body');
    }
    try {
      return await serializeCharacterEditorWrite('character:$id', () async {
        final generated = body['voiceCreation'] != null;
        final ok = await saveWithVoiceCreation<bool>(
          _voiceCreation,
          request,
          body,
          'character:$id',
          () => _facade.update(id, body, verify: voiceEditVerifier(_voiceCreation, body, generated: generated)),
          saved: (ok) => ok,
          replay: (_) => true,
        );
        if (!ok) return JsonResponse.error(404, 'Character not found');
        return JsonResponse.ok(await _facade.detail(id) ?? {'status': 'ok'});
      });
    } on FormatException catch (error) {
      return JsonResponse.badRequest(error.message);
    } on CardEditConflict catch (error) {
      return JsonResponse.error(409, error.message, extra: {'conflictField': error.field});
    } on StateError catch (error) {
      return JsonResponse.error(409, error.message);
    }
  }

  Future<shelf.Response> _delete(shelf.Request request, String id) async {
    final auth = _authoring;
    if (auth == null) return JsonResponse.error(503, 'Unavailable');
    return _guardedVoiceActivation(() async {
      final ok = await auth.delete(id);
      if (!ok) return JsonResponse.error(404, 'Character not found');
      return JsonResponse.ok({'status': 'deleted'});
    });
  }

  Future<shelf.Response> _avatars(shelf.Request request, String id) async {
    final auth = _authoring;
    if (auth == null) return JsonResponse.error(503, 'Unavailable');
    return JsonResponse.ok({'avatars': await auth.avatars(id)});
  }

  Future<shelf.Response> _deletePortrait(shelf.Request request, String id) async {
    final auth = _authoring;
    if (auth == null) return JsonResponse.error(503, 'Unavailable');
    return _guardedVoiceActivation(() async {
      final ok = await auth.deletePortrait(id);
      if (!ok) return JsonResponse.error(409, 'No gallery avatar to promote');
      return JsonResponse.ok({'avatars': await auth.avatars(id)});
    });
  }

  Future<shelf.Response> _addAvatar(shelf.Request request, String id) async {
    final auth = _authoring;
    if (auth == null) return JsonResponse.error(503, 'Unavailable');
    final List<int> bytes;
    try {
      bytes = await RequestBody.readBytes(request, maxBytes: RequestBody.uploadMaxBytes);
    } catch (_) {
      return JsonResponse.error(413, 'File too large');
    }
    if (bytes.isEmpty) return JsonResponse.badRequest('Empty upload');
    return _guardedVoiceActivation(() async {
      final ok = await auth.addAvatar(id, bytes, request.url.queryParameters['label']);
      if (!ok) return JsonResponse.error(404, 'Character not found');
      return JsonResponse.ok({'avatars': await auth.avatars(id)});
    });
  }

  Future<shelf.Response> _addLook(shelf.Request request, String id) async {
    final auth = _authoring;
    if (auth == null) return JsonResponse.error(503, 'Unavailable');
    final List<int> bytes;
    try {
      bytes = await RequestBody.readBytes(request, maxBytes: RequestBody.uploadMaxBytes);
    } catch (_) {
      return JsonResponse.error(413, 'File too large');
    }
    if (bytes.isEmpty) return JsonResponse.badRequest('Empty upload');
    return _guardedVoiceActivation(() async {
      final ok = await auth.addLook(id, bytes);
      if (!ok) return JsonResponse.error(404, 'Character not found');
      return JsonResponse.ok({'avatars': await auth.avatars(id)});
    });
  }

  Future<shelf.Response> _setFavorite(shelf.Request request, String id) async {
    final auth = _authoring;
    if (auth == null) return JsonResponse.error(503, 'Unavailable');
    return _guardedVoiceActivation(() async {
      final ok = await auth.setFavorite(id, request.url.queryParameters['avatarId']);
      if (!ok) return JsonResponse.error(404, 'Character not found');
      return JsonResponse.ok({'avatars': await auth.avatars(id)});
    });
  }

  Future<shelf.Response> _avatarImage(shelf.Request request, String id, String avatarId) async {
    final auth = _authoring;
    if (auth == null) return shelf.Response.notFound('Unavailable');
    return _thumbs.serve(request, await auth.avatarFile(id, avatarId));
  }

  Future<shelf.Response> _setPrime(shelf.Request request, String id, String avatarId) async {
    final auth = _authoring;
    if (auth == null) return JsonResponse.error(503, 'Unavailable');
    return _guardedVoiceActivation(() async {
      final ok = await auth.setPrime(id, avatarId);
      if (!ok) return JsonResponse.error(404, 'Avatar not found');
      return JsonResponse.ok({'avatars': await auth.avatars(id)});
    });
  }

  Future<shelf.Response> _removeAvatar(shelf.Request request, String id, String avatarId) async {
    final auth = _authoring;
    if (auth == null) return JsonResponse.error(503, 'Unavailable');
    return _guardedVoiceActivation(() async {
      final ok = await auth.removeAvatar(id, avatarId);
      if (!ok) return JsonResponse.error(404, 'Character not found');
      return JsonResponse.ok({'avatars': await auth.avatars(id)});
    });
  }

  Future<shelf.Response> _guardedVoiceActivation(Future<shelf.Response> Function() write) async {
    try {
      return await write();
    } on CharacterVoiceActivationConflict catch (error) {
      return JsonResponse.error(409, error.message);
    }
  }
}
