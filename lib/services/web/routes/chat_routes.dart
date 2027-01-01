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

import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf_router/shelf_router.dart';

import 'package:front_porch_ai/services/chat/chat_command_handler/slash_command_catalog.dart';
import 'package:front_porch_ai/services/services.dart' show FeelingsRescore;
import 'package:front_porch_ai/services/web/facade/chat_facade.dart';
import 'package:front_porch_ai/services/web/facade/chat_tools/chat_tools_chaos.dart';
import 'package:front_porch_ai/services/web/util/util.dart';
import 'chat_place_move_route.dart';
import 'chat_host_turn_route.dart';
import 'chat_slop_routes.dart';
import 'chat_persona_routes.dart';

class WebChatRoutes {
  WebChatRoutes(this._facade, Router router) {
    router.get('/api/chat/state', _state);
    router.get('/api/chat/context-budget', _contextBudget);
    router.post('/api/chat/context-budget/refresh', _refreshContextBudget);
    router.get('/api/chat/participant/<id>/realism', _participantRealism);
    router.get('/api/chat/sessions', _sessions);
    router.get('/api/chat/slash-commands', _slashCommands);
    registerPersonaRoutes(router, _facade);
    router.post('/api/chat/select', _select);
    router.post('/api/chat/select-group', _selectGroup);
    router.post('/api/chat/start-fresh', _startFresh);
    router.post('/api/chat/send', _send);
    router.post('/api/chat/guest-picker/dismiss', (r) => handleDismissGuestPicker(_facade));
    router.post('/api/chat/chance-time/accept', _acceptChanceTime);
    registerSceneLocationRoutes(router, _facade);
    router.post('/api/chat/chance-time/spin', _spinChanceTime);
    router.post('/api/chat/stop', _stop);
    router.post('/api/chat/regenerate', _regenerate);
    router.post('/api/chat/continue', _continue);
    router.post('/api/chat/host-turn', (r) => handleHostTurn(_facade, r));
    router.post('/api/chat/fork', _fork);
    router.post('/api/chat/impersonate', _impersonate);
    router.post('/api/chat/swipe', _swipe);
    router.get('/api/chat/variants', _variants);
    router.post('/api/chat/select-variant', _selectVariant);
    router.post('/api/chat/edit', _edit);
    router.post('/api/chat/slop-reroll', (r) => handleSlopReroll(_facade, r));
    router.post('/api/chat/slop-exceptions', (r) => handleSlopException(_facade, r));
    router.post('/api/chat/delete', _delete);
    router.post('/api/chat/insert-image', _insertImage);
    router.post('/api/chat/image-review', _imageReview);
    router.post('/api/chat/tool-test', _toolTest);
    router.post('/api/chat/reprocess-needs', _reprocessNeeds);
    router.post('/api/chat/reprocess-feelings', _reprocessFeelings);
    router.post('/api/chat/revert-needs-reprocess', _revertNeedsReprocess);
    router.post('/api/chat/author-note', _authorNote);
    router.post('/api/chat/theme-overrides', _setThemeOverrides);
    router.get('/api/chat/lorebook', _chatLorebook);
    router.post('/api/chat/lorebook', _setChatLorebook);
    router.post('/api/chat/lore-preview', _lorePreview);
    router.post('/api/chat/session', _session);
    router.post('/api/chat/history-older', _historyOlder);
  }

  final ChatFacade _facade;

  shelf.Response _state(shelf.Request request) => JsonResponse.ok(_facade.state());

  shelf.Response _contextBudget(shelf.Request request) {
    final raw = request.url.queryParameters['index'];
    final index = raw == null ? null : int.tryParse(raw);
    if (raw != null && index == null) {
      return JsonResponse.badRequest('index must be a number');
    }
    final body = _facade.contextBudget(index: index);
    if (body == null) {
      return JsonResponse.error(404, 'No prompt was kept for that reply');
    }
    return JsonResponse.ok(body);
  }

  Future<shelf.Response> _refreshContextBudget(shelf.Request request) async => JsonResponse.ok(await _facade.refreshContextBudget());

  Future<shelf.Response> _toolTest(shelf.Request request) async => JsonResponse.ok(await _facade.testToolCalling());

  shelf.Response _chatLorebook(shelf.Request request) => JsonResponse.ok(_facade.chatLorebookRows());

  Future<shelf.Response> _setChatLorebook(shelf.Request request) async {
    final body = await _json(request);
    final stale = _staleSession(body);
    if (stale != null) return stale;
    final ok = await _facade.setChatLorebook(body['entries']);
    if (!ok) return JsonResponse.error(409, 'No active chat session');
    return JsonResponse.ok({'ok': true});
  }

  Future<shelf.Response> _lorePreview(shelf.Request request) async {
    final body = await _json(request);
    return JsonResponse.ok({'matches': _facade.lorePreview(body['draft']?.toString() ?? '')});
  }

  shelf.Response _participantRealism(shelf.Request request, String id) {
    // `null` when the id is not in the current chat's cast. The page can still
    // be showing the previous chat's cast for one poll while another client
    // switches chats (the sidebar follows the speaker, so it re-reads the
    // panel). That id has no panel to show here, which is an empty answer, not
    // a failed request.
    return JsonResponse.ok(_facade.participantRealism(id));
  }

  Future<shelf.Response> _sessions(shelf.Request request) async => JsonResponse.ok({
    'sessions': await _facade.sessions(characterId: request.url.queryParameters['characterId'], groupId: request.url.queryParameters['groupId']),
  });

  shelf.Response _slashCommands(shelf.Request request) => JsonResponse.ok([
    for (final c in kSlashCommands) {'command': c.command, 'example': c.example, 'description': c.description},
  ]);

  Future<shelf.Response> _select(shelf.Request request) async {
    final body = await _json(request);
    final id = body['characterId']?.toString();
    if (id == null) return JsonResponse.badRequest('characterId is required');
    final ok = await _facade.select(id);
    if (!ok) return JsonResponse.error(404, 'Character not found');
    return JsonResponse.ok({'status': 'ok', 'sessionId': _facade.currentSessionId});
  }

  Future<shelf.Response> _selectGroup(shelf.Request request) async {
    final body = await _json(request);
    final id = body['groupId']?.toString();
    if (id == null) return JsonResponse.badRequest('groupId is required');
    final ok = await _facade.selectGroup(id);
    if (!ok) return JsonResponse.error(404, 'Group not found');
    return JsonResponse.ok({'status': 'ok', 'sessionId': _facade.currentSessionId});
  }

  Future<shelf.Response> _startFresh(shelf.Request request) async {
    final body = await _json(request);
    final characterId = body['characterId']?.toString();
    final groupId = body['groupId']?.toString();
    if ((characterId == null || characterId.isEmpty) && (groupId == null || groupId.isEmpty)) {
      return JsonResponse.badRequest('characterId or groupId is required');
    }
    final ok = await _facade.startFreshChat(characterId: characterId, groupId: groupId, personaId: body['personaId']?.toString() ?? '');
    if (!ok) return JsonResponse.error(404, 'Character or group not found');
    return JsonResponse.ok({'status': 'ok', 'sessionId': _facade.currentSessionId});
  }

  Future<shelf.Response> _historyOlder(shelf.Request request) async {
    final loaded = await _facade.loadOlderHistory();
    return JsonResponse.ok({'ok': true, 'loaded': loaded, 'hasOlderHistory': _facade.state()['hasOlderHistory'] == true});
  }

  Future<shelf.Response> _send(shelf.Request request) async {
    final body = await _json(request);
    final stale = _staleSession(body);
    if (stale != null) return stale;
    final text = body['text']?.toString() ?? '';
    final image = decodeChatSendImage(body['imageBase64']);
    if (text.trim().isEmpty && image == null) {
      return JsonResponse.badRequest('text is required');
    }
    final testing = _facade.sendRefusal(text, withImage: image != null);
    if (testing != null) return JsonResponse.badRequest(testing);
    final busy = _facade.sendBusyReason;
    if (busy != null) {
      return JsonResponse.error(409, '$busy Send it again once it finishes.');
    }
    final lookupBlock = _facade.lookupCommandBlock(text);
    if (lookupBlock != null) return JsonResponse.badRequest(lookupBlock);
    _facade.send(text, imageBytes: image);
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _acceptChanceTime(shelf.Request request) async {
    await _facade.acceptChanceTime();
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _spinChanceTime(shelf.Request request) async {
    final body = await _json(request);
    final memberId = body['memberId']?.toString();
    if (!requestManualSpin(chat: _facade.chat, memberId: memberId == null || memberId.isEmpty ? null : memberId)) {
      return JsonResponse.badRequest('Chaos is off or an event is already pending');
    }
    return JsonResponse.ok({'status': 'ok'});
  }

  shelf.Response _stop(shelf.Request request) {
    _facade.stop();
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _regenerate(shelf.Request request) async {
    final body = await _json(request);
    final stale = _staleSession(body);
    if (stale != null) return stale;
    final target = body['target'];
    if (target != null && target != 'mainCharacter') {
      return JsonResponse.badRequest('unknown regenerate target');
    }
    _facade.regenerate(
      critique: body['critique']?.toString(),
      webQuery: body['webQuery']?.toString(),
      wikiQuery: body['wikiQuery']?.toString(),
      mainCharacter: target == 'mainCharacter',
    );
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _continue(shelf.Request request) async {
    final body = await _json(request);
    final stale = _staleSession(body);
    if (stale != null) return stale;
    _facade.continueGeneration();
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _fork(shelf.Request request) async {
    final body = await _json(request);
    final stale = _staleSession(body);
    if (stale != null) return stale;
    final index = body['index'];
    if (index is! int) return JsonResponse.badRequest('index is required');
    final sessionId = await _facade.fork(index);
    if (sessionId == null) {
      return JsonResponse.error(409, 'Cannot fork at that message');
    }
    return JsonResponse.ok({'status': 'ok', 'sessionId': sessionId});
  }

  Future<shelf.Response> _impersonate(shelf.Request request) async {
    final body = await _json(request);
    final stale = _staleSession(body);
    if (stale != null) return stale;
    _facade.impersonate(body['prefix']?.toString() ?? '');
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _swipe(shelf.Request request) async {
    final body = await _json(request);
    final stale = _staleSession(body);
    if (stale != null) return stale;
    final index = body['messageIndex'];
    final direction = body['direction'];
    if (index is! int || direction is! int) {
      return JsonResponse.badRequest('messageIndex and direction are required');
    }
    _facade.swipe(index, direction, critique: body['critique']?.toString());
    return JsonResponse.ok({'status': 'ok'});
  }

  shelf.Response _variants(shelf.Request request) {
    final raw = request.url.queryParameters['messageIndex'];
    final index = int.tryParse(raw ?? '');
    if (index == null) {
      return JsonResponse.badRequest('messageIndex is required');
    }
    return JsonResponse.ok(_facade.variants(index));
  }

  Future<shelf.Response> _selectVariant(shelf.Request request) async {
    final body = await _json(request);
    final stale = _staleSession(body);
    if (stale != null) return stale;
    final index = body['messageIndex'];
    final variantIndex = body['variantIndex'];
    if (index is! int || variantIndex is! int) {
      return JsonResponse.badRequest('messageIndex and variantIndex are required');
    }
    await _facade.selectVariant(index, variantIndex);
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _edit(shelf.Request request) async {
    final body = await _json(request);
    final stale = _staleSession(body);
    if (stale != null) return stale;
    final index = body['index'];
    final text = body['text']?.toString();
    if (index is! int || text == null) {
      return JsonResponse.badRequest('index and text are required');
    }
    _facade.edit(index, text);
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _delete(shelf.Request request) async {
    final body = await _json(request);
    final stale = _staleSession(body);
    if (stale != null) return stale;
    final index = body['index'];
    if (index is! int) return JsonResponse.badRequest('index is required');
    _facade.delete(index);
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _imageReview(shelf.Request request) async {
    final body = await _json(request);
    final stale = _staleSession(body);
    if (stale != null) return stale;
    final prompt = body['prompt']?.toString().trim();
    _facade.resolveImageReview((prompt == null || prompt.isEmpty) ? null : prompt);
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _insertImage(shelf.Request request) async {
    final body = await _json(request);
    final stale = _staleSession(body);
    if (stale != null) return stale;
    final filename = body['filename']?.toString();
    if (filename == null || filename.trim().isEmpty) {
      return JsonResponse.badRequest('filename is required');
    }
    final prompt = body['prompt']?.toString() ?? '';
    final ok = await _facade.insertImage(filename, prompt: prompt);
    if (!ok) return JsonResponse.error(404, 'Saved image not found');
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _reprocessNeeds(shelf.Request request) async {
    final body = await _json(request);
    final stale = _staleSession(body);
    if (stale != null) return stale;
    final index = body['index'];
    final critique = body['critique']?.toString().trim() ?? '';
    if (index is! int) return JsonResponse.badRequest('index is required');
    if (critique.isEmpty) {
      return JsonResponse.badRequest('critique is required');
    }
    final rawNeeds = body['needs'];
    final onlyNeeds = rawNeeds is List ? rawNeeds.map((n) => n.toString().trim().toLowerCase()).where((n) => n.isNotEmpty).toSet() : const <String>{};
    final ok = await _facade.reprocessNeeds(index, critique, onlyNeeds: onlyNeeds);
    if (!ok) return JsonResponse.error(409, 'Message cannot be reprocessed');
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _reprocessFeelings(shelf.Request request) async {
    final body = await _json(request);
    final stale = _staleSession(body);
    if (stale != null) return stale;
    final index = body['index'];
    if (index is! int) return JsonResponse.badRequest('index is required');
    return switch (await _facade.reprocessFeelings(index)) {
      FeelingsRescore.scored => JsonResponse.ok({'status': 'ok'}),
      FeelingsRescore.refused => JsonResponse.error(409, "This reply can't be scored again right now."),
      FeelingsRescore.unreadable => JsonResponse.error(
        409,
        "The model's answer couldn't be read, so this reply keeps the "
        'feelings it had. You can try again.',
      ),
    };
  }

  Future<shelf.Response> _revertNeedsReprocess(shelf.Request request) async {
    final body = await _json(request);
    final stale = _staleSession(body);
    if (stale != null) return stale;
    final index = body['index'];
    if (index is! int) return JsonResponse.badRequest('index is required');
    final ok = await _facade.revertNeedsReprocess(index);
    if (!ok) return JsonResponse.error(409, 'Nothing to revert');
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _authorNote(shelf.Request request) async {
    final body = await _json(request);
    final stale = _staleSession(body);
    if (stale != null) return stale;
    final note = body['authorNote']?.toString() ?? '';
    final strength = body['strength'] is int ? body['strength'] as int : null;
    final enabled = body['enabled'] is bool ? body['enabled'] as bool : null;
    _facade.setAuthorNote(note, strength: strength, enabled: enabled);
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _setThemeOverrides(shelf.Request request) async {
    final body = await _json(request);
    final stale = _staleSession(body);
    if (stale != null) return stale;
    final overrides = Map<String, dynamic>.of(body)..remove('sessionId');
    final ok = await _facade.setThemeOverrides(overrides);
    if (!ok) return JsonResponse.error(400, 'No active session');
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _session(shelf.Request request) async {
    final body = await _json(request);
    final action = body['action']?.toString();
    final rawIds = body['sessionIds'];
    if (action == 'delete-many' &&
        (rawIds is! List ||
            rawIds.isEmpty ||
            rawIds.any((id) => id is! String || id.isEmpty))) {
      return JsonResponse.badRequest(
        'A nonempty list of sessionIds is required.',
      );
    }
    if (action == 'rename' &&
        (body['sessionId'] is! String ||
            body['name'] is! String ||
            body['description'] is! String)) {
      return JsonResponse.badRequest(
        'sessionId, name and description are required.',
      );
    }
    String? sessionId;
    try {
      sessionId = await _facade.session(
        action: action,
        sessionId: body['sessionId']?.toString(),
        sessionIds: action == 'delete-many'
            ? List<String>.from(rawIds as List)
            : null,
        name: action == 'rename' ? body['name'] as String : null,
        description: action == 'rename' ? body['description'] as String : null,
        startReplacement: body['startReplacement'] != false,
      );
    } on StateError catch (error) {
      if (action != 'delete' && action != 'delete-many') rethrow;
      return JsonResponse.error(409, error.message);
    }
    if (sessionId == null &&
        !['new', 'delete', 'delete-many', 'rename'].contains(action)) {
      return JsonResponse.badRequest('sessionId or action is required');
    }
    return JsonResponse.ok({'status': 'ok', 'sessionId': sessionId});
  }

  shelf.Response? _staleSession(Map<String, dynamic> body) {
    if (!body.containsKey('sessionId') || body['sessionId'] == null) {
      return null;
    }
    final expected = body['sessionId'];
    if (expected is! String || expected.isEmpty || expected != _facade.currentSessionId) {
      return JsonResponse.error(409, 'Chat switched to another conversation. Reload and try again.', extra: const {'code': 'stale_session'});
    }
    return null;
  }

  Future<Map<String, dynamic>> _json(shelf.Request request) async {
    try {
      return await RequestBody.readJsonMap(request);
    } catch (_) {
      return const {};
    }
  }
}
