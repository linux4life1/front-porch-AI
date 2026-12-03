// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The persona endpoints: the global default picker (/api/personas/*) and
// the per-chat voice (/api/chat/persona). Own file for the same reason
// chat_place_move_route.dart has one — chat_routes.dart sits at the 500-
// line ratchet — and the family registers as a set so the big chat router
// carries one line for it. Routes, order and copy are unchanged from when
// these lived inline; only the file moved.

import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf_router/shelf_router.dart';

import 'package:front_porch_ai/services/web/facade/chat_facade.dart';
import 'package:front_porch_ai/services/web/util/util.dart';

void registerPersonaRoutes(Router router, ChatFacade facade) {
  router.get('/api/personas', (r) => _personas(facade, r));
  router.post('/api/personas/select', (r) => _selectPersona(facade, r));
  router.post('/api/chat/persona', (r) => _selectChatPersona(facade, r));
  router.post('/api/personas/create', (r) => _createPersona(facade, r));
  router.get('/api/personas/<id>/detail', (r, id) => _personaDetail(facade, r, id));
  router.post('/api/personas/<id>/delete', (r, id) => _deletePersona(facade, r, id));
  router.post('/api/personas/import', (r) => _importPersonas(facade, r));
  router.get('/api/personas/<id>/export.json', (r, id) => _exportPersona(facade, r, id));
  router.get('/api/personas/export-all.json', (r) => _exportAllPersonas(facade, r));
  router.get('/api/personas/<id>/avatar', (r, id) => _personaAvatar(facade, r, id));
  router.post('/api/personas/<id>', (r, id) => _updatePersona(facade, r, id));
}

shelf.Response _personas(ChatFacade facade, shelf.Request request) => JsonResponse.ok({'personas': facade.personas()});

Future<shelf.Response> _selectPersona(ChatFacade facade, shelf.Request request) async {
  final body = await _json(request);
  final id = body['id']?.toString();
  if (id == null) return JsonResponse.badRequest('id is required');
  final ok = await facade.setPersona(id);
  if (!ok) return JsonResponse.error(404, 'Persona not found');
  return JsonResponse.ok({'status': 'ok'});
}

Future<shelf.Response> _selectChatPersona(ChatFacade facade, shelf.Request request) async {
  final body = await _json(request);
  final id = body['id']?.toString();
  if (id == null) return JsonResponse.badRequest('id is required');
  final ok = await facade.setChatPersona(id);
  if (!ok) return JsonResponse.error(404, 'Persona not found');
  return JsonResponse.ok({'status': 'ok'});
}

Future<shelf.Response> _createPersona(ChatFacade facade, shelf.Request request) async {
  final body = await _json(request);
  if ((body['name']?.toString().trim() ?? '').isEmpty) {
    return JsonResponse.badRequest('name is required');
  }
  final ok = await facade.createPersona(body);
  if (!ok) return JsonResponse.error(503, 'Personas unavailable');
  return JsonResponse.ok({'personas': facade.personas()});
}

shelf.Response _personaDetail(ChatFacade facade, shelf.Request request, String id) {
  final detail = facade.personaDetail(id);
  if (detail == null) return JsonResponse.error(404, 'Persona not found');
  return JsonResponse.ok(detail);
}

Future<shelf.Response> _updatePersona(ChatFacade facade, shelf.Request request, String id) async {
  final ok = await facade.updatePersona(id, await _json(request));
  if (!ok) return JsonResponse.error(404, 'Persona not found');
  return JsonResponse.ok({'personas': facade.personas()});
}

Future<shelf.Response> _deletePersona(ChatFacade facade, shelf.Request request, String id) async {
  final ok = await facade.deletePersona(id);
  if (!ok) {
    return JsonResponse.error(409, 'Cannot delete (last persona or unknown)');
  }
  return JsonResponse.ok({'personas': facade.personas()});
}

Future<shelf.Response> _importPersonas(ChatFacade facade, shelf.Request request) async {
  String text;
  try {
    text = await RequestBody.readString(request);
  } on BodyTooLarge {
    return JsonResponse.error(413, 'Persona file is too large (8 MB cap).');
  }
  if (text.trim().isEmpty) {
    return JsonResponse.error(400, 'Please select a file first');
  }
  try {
    final imported = await facade.personaOps.importJson(text);
    if (imported == null) {
      return JsonResponse.error(400, 'Import failed — unrecognized format');
    }
    return JsonResponse.ok({'status': 'ok', 'imported': imported, 'personas': facade.personas()});
  } on StateError catch (e) {
    return JsonResponse.error(503, e.message);
  } catch (_) {
    return JsonResponse.error(400, 'Import failed — unrecognized format');
  }
}

Future<shelf.Response> _exportPersona(ChatFacade facade, shelf.Request request, String id) async {
  final ({String filename, List<int> bytes})? out;
  try {
    out = await facade.personaOps.exportJson(id);
  } catch (_) {
    return JsonResponse.error(500, 'Export failed');
  }
  if (out == null) return JsonResponse.error(404, 'Persona not found');
  return shelf.Response.ok(
    out.bytes,
    headers: {'content-type': 'application/json', 'content-disposition': 'attachment; filename="${out.filename}"'},
  );
}

Future<shelf.Response> _exportAllPersonas(ChatFacade facade, shelf.Request request) async {
  final ({String filename, List<int> bytes})? out;
  try {
    out = await facade.personaOps.exportAllJson();
  } catch (_) {
    return JsonResponse.error(500, 'Export failed');
  }
  if (out == null) return JsonResponse.error(503, 'Unavailable');
  return shelf.Response.ok(
    out.bytes,
    headers: {'content-type': 'application/json', 'content-disposition': 'attachment; filename="${out.filename}"'},
  );
}

Future<shelf.Response> _personaAvatar(ChatFacade facade, shelf.Request request, String id) async {
  final ({List<int> bytes, String contentType})? img;
  try {
    img = await facade.personaOps.avatar(id);
  } catch (_) {
    return JsonResponse.error(500, 'Avatar read failed');
  }
  if (img == null) return JsonResponse.error(404, 'No avatar');
  return shelf.Response.ok(img.bytes, headers: {'content-type': img.contentType});
}

Future<Map<String, dynamic>> _json(shelf.Request request) async {
  try {
    return await RequestBody.readJsonMap(request);
  } catch (_) {
    return const {};
  }
}
