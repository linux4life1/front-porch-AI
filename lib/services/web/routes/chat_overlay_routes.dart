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

import 'package:front_porch_ai/services/chat_service.dart';
import 'package:front_porch_ai/services/web/facade/chat_facade.dart';
import 'package:front_porch_ai/services/web/util/util.dart';

/// The buttons on the chat's processing overlays: stop the reply during the
/// Realism read, dismiss the notice that follows, skip the goal check; plus
/// the transient UNDO after an exit, and Director Mode's auto-chat and
/// standing directions (scene goal, whispers), and a group member's Away /
/// Back.
class WebChatOverlayRoutes {
  WebChatOverlayRoutes(this._facade, Router router) {
    router.post('/api/chat/cancel-realism', _cancelRealism);
    router.post('/api/chat/stopped-reply/dismiss', _dismissStoppedReply);
    router.post('/api/chat/skip-objective-check', _skipObjectiveCheck);
    router.post('/api/chat/exit-undo', _undoExit);
    router.post('/api/chat/director/autoplay', _autoPlay);
    router.post('/api/chat/director/delay', _delay);
    router.post('/api/chat/director/budget', _budget);
    router.post('/api/chat/director/goal', _goal);
    router.post('/api/chat/director/whisper', _whisper);
    router.post('/api/chat/cast/away', _memberAway);
    router.post('/api/chat/cast/queue', _memberQueue);
  }

  final ChatFacade _facade;

  shelf.Response _cancelRealism(shelf.Request request) {
    _facade.cancelRealismEval();
    return JsonResponse.ok({'status': 'ok'});
  }

  shelf.Response _dismissStoppedReply(shelf.Request request) {
    _facade.dismissStoppedReplyNotice();
    return JsonResponse.ok({'status': 'ok'});
  }

  shelf.Response _skipObjectiveCheck(shelf.Request request) {
    _facade.skipObjectiveCheck();
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _undoExit(shelf.Request request) async {
    await _facade.undoLastExit();
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _autoPlay(shelf.Request request) async {
    final body = await RequestBody.readJsonMap(request);
    _facade.setAutoPlay(body['on'] == true, pause: body['pause'] == true);
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _delay(shelf.Request request) async {
    final body = await RequestBody.readJsonMap(request);
    final seconds = body['seconds'];
    if (seconds is! num) return JsonResponse.badRequest('seconds is required');
    await _facade.setDirectorDelay(seconds.toDouble());
    return JsonResponse.ok({'status': 'ok'});
  }

  Future<shelf.Response> _budget(shelf.Request request) async {
    final body = await RequestBody.readJsonMap(request);
    final turns = body['turns'];
    if (turns is! num) return JsonResponse.badRequest('turns is required');
    await _facade.setDirectorTurnBudget(turns.toInt());
    return JsonResponse.ok({'status': 'ok'});
  }

  /// `{text}` pins the scene goal; an empty text clears it.
  Future<shelf.Response> _goal(shelf.Request request) async {
    final body = await RequestBody.readJsonMap(request);
    final text = body['text'];
    if (text is! String) return JsonResponse.badRequest('text is required');
    await _facade.setDirectorGoal(text);
    return JsonResponse.ok({'status': 'ok'});
  }

  /// `{id, text}` sets a member's whisper; an empty text clears it.
  Future<shelf.Response> _whisper(shelf.Request request) async {
    final body = await RequestBody.readJsonMap(request);
    final id = body['id'];
    final text = body['text'];
    if (id is! String || id.isEmpty || text is! String) {
      return JsonResponse.badRequest('id and text are required');
    }
    await _facade.setDirectorWhisper(id, text);
    return JsonResponse.ok({'status': 'ok'});
  }

  /// `{id, away}` sets or clears a group member's Away. 409 mid-turn or for
  /// a member not in the scene.
  Future<shelf.Response> _memberAway(shelf.Request request) async {
    final body = await RequestBody.readJsonMap(request);
    final id = body['id'];
    final away = body['away'];
    if (id is! String || id.isEmpty || away is! bool) {
      return JsonResponse.badRequest('id and away are required');
    }
    final changed = await _facade.setMemberAway(id, away: away);
    if (!changed) {
      return JsonResponse.error(409, 'That member cannot change right now');
    }
    return JsonResponse.ok({'status': 'ok'});
  }

  /// Cast chip "Next": hold a cast member (full or lite guest) to answer
  /// the next turn; `queue: false` cancels. Desktop's chip pill, same slot
  /// (`ChatService.queueSpeaker`). Via `facade.chat` so the 499-line facade
  /// does not cross the ratchet for four lines of glue.
  Future<shelf.Response> _memberQueue(shelf.Request request) async {
    final body = await RequestBody.readJsonMap(request);
    final id = body['id'];
    final queue = body['queue'];
    if (id is! String || id.isEmpty || queue is! bool) {
      return JsonResponse.badRequest('id and queue are required');
    }
    final chat = _facade.chat;
    if (queue) {
      final member = chat.cast.where((e) => e.id == id).firstOrNull;
      if (member == null) {
        return JsonResponse.error(409, 'That member is not in the cast');
      }
      chat.queueSpeaker(member.card);
      // Honest failure: the service holds a group row (full member or
      // lite guest) or a 1:1 Scene Guest. The 1:1 host answers by
      // default, so "holding" them releases the hold — no hold at the
      // end is legitimate there. Anything else ending unheld is real,
      // and the UI must hear it instead of watching a pill that never
      // lights.
      if (!identical(chat.queuedSpeaker, member.card) && !member.isHost) {
        return JsonResponse.error(
          409,
          'That member cannot be queued right now',
        );
      }
    } else {
      chat.clearQueuedSpeaker();
    }
    return JsonResponse.ok({'status': 'ok'});
  }
}
