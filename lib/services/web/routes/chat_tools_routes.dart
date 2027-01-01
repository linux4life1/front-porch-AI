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

import 'package:front_porch_ai/services/services.dart' show OneShotMode;
import 'package:front_porch_ai/services/web/facade/chat_tools_facade.dart';
import 'package:front_porch_ai/services/web/routes/chat_tools_growth_routes.dart';
import 'package:front_porch_ai/services/web/routes/chat_tools_member_toggles.dart';
import 'package:front_porch_ai/services/web/routes/chat_tools_memory_bank_routes.dart';
import 'package:front_porch_ai/services/web/util/util.dart';

class WebChatToolsRoutes {
  WebChatToolsRoutes(this._facade, Router router) {
    router.get('/api/chat/tools', _state);
    router.post('/api/chat/tools/settings', _settings);
    router.post('/api/chat/tools/wiki', _wiki);
    router.post('/api/chat/tools/toggle', _toggle);
    router.post('/api/chat/tools/member-recovery', _memberRecovery);
    router.post('/api/chat/tools/time', _time);
    router.get('/api/chat/tools/calendar', _calendar);
    router.get('/api/chat/tools/timeline', _timeline);
    router.get('/api/chat/tools/promises', _promises);
    router.get('/api/chat/tools/belongings', _belongings);
    router.post('/api/chat/tools/promise-resolve', _promiseResolve);
    router.post('/api/chat/tools/pocket-remove', _pocketRemove);
    router.post('/api/chat/tools/pocket-add', _pocketAdd);
    router.post('/api/chat/tools/to-story', _toStory);
    router.post('/api/chat/tools/summary', _summary);
    router.post('/api/chat/tools/objective', _objective);
    router.post('/api/chat/tools/task', _task);
    router.get('/api/chat/tools/growth', _growthGet);
    router.post('/api/chat/tools/growth', _growthPost);
    router.get('/api/chat/tools/growth/review', _growthReviewGet);
    router.get('/api/chat/tools/growth/moments', (shelf.Request r) => handleMomentsGet(request: r, facade: _facade));
    router.post('/api/chat/tools/growth/review', _growthReviewPost);
    router.get('/api/chat/tools/journal', _journalGet);
    router.post('/api/chat/tools/journal', _journalPost);
    router.get('/api/chat/tools/journal/review', _journalReviewGet);
    router.post('/api/chat/tools/journal/review', _journalReviewPost);
    WebMemoryBankRoutes(_facade, router);
  }

  final ChatToolsFacade _facade;

  shelf.Response _state(shelf.Request request) => JsonResponse.ok(_snapshot(request));

  Map<String, dynamic> _snapshot(shelf.Request request) => _facade.state(participantId: request.url.queryParameters['participant']);

  Future<shelf.Response> _wiki(shelf.Request request) async {
    final body = await _json(request);
    await _facade.setWikiBaseUrl(body['wikiBaseUrl']?.toString() ?? '');
    return JsonResponse.ok(_snapshot(request));
  }

  Future<shelf.Response> _settings(shelf.Request request) async {
    await _facade.applySettings(await _json(request));
    return JsonResponse.ok(_snapshot(request));
  }

  Future<shelf.Response> _pocketRemove(shelf.Request request) async {
    final body = await _json(request);
    await _facade.removePocketItem(
      participantId: request.url.queryParameters['participant'],
      section: body['section']?.toString() ?? '',
      index: (body['index'] as num?)?.toInt() ?? -1,
    );
    return JsonResponse.ok(_snapshot(request));
  }

  Future<shelf.Response> _pocketAdd(shelf.Request request) async {
    final body = await _json(request);
    await _facade.addPocketItem(
      participantId: request.url.queryParameters['participant'],
      section: body['section']?.toString() ?? '',
      name: body['name']?.toString() ?? '',
      gift: body['gift'] == true,
      correction: body['correction'] == true,
    );
    return JsonResponse.ok(_snapshot(request));
  }

  Future<shelf.Response> _toggle(shelf.Request request) async {
    final body = await _json(request);
    final name = body['name']?.toString();
    final value = body['value'];
    if (name == 'oneShotMode') {
      final mode = switch (value) {
        'auto' => OneShotMode.auto,
        'on' => OneShotMode.on,
        'off' => OneShotMode.off,
        _ => null,
      };
      if (mode == null) {
        return JsonResponse.badRequest('value must be auto, on or off');
      }
      await _facade.setOneShotMode(mode);
      return JsonResponse.ok(_snapshot(request));
    }
    if (name == null || value is! bool) {
      return JsonResponse.badRequest('name and bool value are required');
    }
    final memberWrite = memberToggles[name];
    if (memberWrite != null) {
      final id = body['id'];
      if (id is! String || !await memberWrite(_facade, id, value)) {
        return JsonResponse.badRequest('a group member id is required');
      }
      return JsonResponse.ok(_snapshot(request));
    }
    switch (name) {
      case 'realism':
        await _facade.setRealismEnabled(value);
      case 'needs':
        await _facade.setNeedsEnabled(value);
      case 'boonsBogies':
        await _facade.setBbEnabled(value);
      case 'pockets':
        await _facade.setPocketsEnabled(value);
      case 'oneShotEval':
        await _facade.setOneShotEval(value);
      case 'chaos':
        await _facade.setChaosEnabled(value);
      case 'chaosNsfw':
        await _facade.setChaosNsfw(value);
      case 'innerLife':
        final id = body['id'];
        if ((id != null && id is! String) || !await _facade.setInnerLife(id as String?, value)) {
          return JsonResponse.badRequest('Inner Life is unavailable for this character or turn');
        }
      case 'nsfwCooldown':
        await _facade.setAfterglow(value);
      case 'passageOfTime':
        await _facade.setPassageOfTime(value);
      case 'summaryPaused':
        _facade.setSummaryPaused(value);
      case 'director':
        unawaited(_facade.setDirectorMode(value));
      default:
        return JsonResponse.badRequest('Unknown toggle: $name');
    }
    return JsonResponse.ok(_snapshot(request));
  }

  Future<shelf.Response> _time(shelf.Request request) async {
    final body = await _json(request);
    final setClock = DateTime.tryParse(body['setClock']?.toString() ?? '');
    final setStartDate = DateTime.tryParse(body['setStartDate']?.toString() ?? '');
    if (setClock != null) {
      await _facade.setStoryClock(DateTime.utc(setClock.year, setClock.month, setClock.day, setClock.hour, setClock.minute));
      return JsonResponse.ok(_snapshot(request));
    }
    if (setStartDate != null) {
      await _facade.setStoryStartDate(DateTime.utc(setStartDate.year, setStartDate.month, setStartDate.day));
      return JsonResponse.ok(_snapshot(request));
    }
    if (body['abandonToday'] == true) {
      _facade.abandonToday();
      return JsonResponse.ok(_snapshot(request));
    }
    final delta = body['delta'];
    if (delta is! int) {
      return JsonResponse.badRequest('delta (int), setClock, setStartDate, or abandonToday is required');
    }
    await _facade.nudgeTime(delta);
    return JsonResponse.ok(_snapshot(request));
  }

  Future<shelf.Response> _calendar(shelf.Request request) async {
    final owner = request.url.queryParameters['owner'];
    return JsonResponse.ok(await _facade.calendar(owner));
  }

  Future<shelf.Response> _promises(shelf.Request request) async {
    final owner = request.url.queryParameters['owner'];
    return JsonResponse.ok(await _facade.promises(owner));
  }

  Future<shelf.Response> _belongings(shelf.Request request) async {
    final owner = request.url.queryParameters['owner'];
    return JsonResponse.ok(await _facade.belongings(owner));
  }

  Future<shelf.Response> _promiseResolve(shelf.Request request) async {
    final body = await RequestBody.readJsonMap(request);
    final ok = await _facade.resolvePromise(ownerId: body['owner'] as String? ?? '', cardId: body['cardId'] as String? ?? '', kept: body['kept'] == true);
    return JsonResponse.ok({'ok': ok});
  }

  Future<shelf.Response> _timeline(shelf.Request request) async {
    final owner = request.url.queryParameters['owner'];
    return JsonResponse.ok(await _facade.timeline(owner));
  }

  Future<shelf.Response> _toStory(shelf.Request request) async {
    final body = await _json(request);
    final lead = body['lead']?.toString().trim() ?? '';
    final result = await _facade.toStory(
      faithful: body['faithful'] as bool? ?? true,
      length: body['length'] as String? ?? 'Novella',
      pov: body['pov'] as String? ?? 'Third Person Limited',
      lead: lead.isEmpty ? null : lead,
    );
    return result.containsKey('error') ? JsonResponse.badRequest(result['error'] as String) : JsonResponse.ok(result);
  }

  Future<shelf.Response> _summary(shelf.Request request) async {
    if (!_facade.journalEnabled) {
      return JsonResponse.error(409, 'Journal is off');
    }
    final body = await _json(request);
    final action = body['action']?.toString();
    if (action == 'regenerate') {
      await _facade.regenerateSummary();
    } else if (body.containsKey('text')) {
      _facade.setSummaryText(body['text']?.toString() ?? '');
    } else {
      return JsonResponse.badRequest('action=regenerate or text is required');
    }
    return JsonResponse.ok(_snapshot(request));
  }

  Future<shelf.Response> _objective(shelf.Request request) async {
    final body = await _json(request);
    final action = body['action']?.toString();
    switch (action) {
      case 'set':
        final goal = body['goal']?.toString();
        if (goal == null || goal.trim().isEmpty) {
          return JsonResponse.badRequest('goal is required');
        }
        await _facade.setObjective(
          goal,
          isPrimary: body['isPrimary'] != false,
          participantId: body['participant']?.toString() ?? request.url.queryParameters['participant'],
        );
      case 'generate':
        final id = body['id']?.toString();
        if (id == null) return JsonResponse.badRequest('id is required');
        final ok = await _facade.generateTasks(id, taskCount: body['taskCount'] is int ? body['taskCount'] as int : 5, nsfw: body['nsfw'] == true);
        if (!ok) return JsonResponse.error(404, 'Objective not found');
      case 'frequency':
        final id = body['id']?.toString();
        final freq = body['frequency'];
        if (id == null || freq is! int) {
          return JsonResponse.badRequest('id and frequency are required');
        }
        if (!await _facade.setCheckFrequency(id, freq)) {
          return JsonResponse.error(404, 'Objective not found');
        }
      case 'check':
        _facade.checkCompletion();
      case 'clear':
        final id = body['id']?.toString();
        if (id == null) return JsonResponse.badRequest('id is required');
        if (!await _facade.clearObjective(id)) {
          return JsonResponse.error(404, 'Objective not found');
        }
      case 'promote':
        final id = body['id']?.toString();
        if (id == null) return JsonResponse.badRequest('id is required');
        if (!await _facade.promoteObjective(id)) {
          return JsonResponse.error(404, 'Objective not found');
        }
      default:
        return JsonResponse.badRequest('Unknown objective action: $action');
    }
    return JsonResponse.ok(_snapshot(request));
  }

  Future<shelf.Response> _task(shelf.Request request) async {
    final body = await _json(request);
    final action = body['action']?.toString();
    final id = body['id']?.toString();
    if (id == null) return JsonResponse.badRequest('id is required');
    bool ok;
    switch (action) {
      case 'add':
        final desc = body['description']?.toString();
        if (desc == null || desc.trim().isEmpty) {
          return JsonResponse.badRequest('description is required');
        }
        ok = await _facade.addTask(id, desc);
      case 'toggle':
        final i = body['taskIndex'];
        if (i is! int) return JsonResponse.badRequest('taskIndex is required');
        ok = await _facade.toggleTask(id, i);
      case 'update':
        final i = body['taskIndex'];
        final desc = body['description']?.toString();
        if (i is! int || desc == null) {
          return JsonResponse.badRequest('taskIndex and description required');
        }
        ok = await _facade.updateTask(id, i, desc);
      case 'remove':
        final i = body['taskIndex'];
        if (i is! int) return JsonResponse.badRequest('taskIndex is required');
        ok = await _facade.removeTask(id, i);
      default:
        return JsonResponse.badRequest('Unknown task action: $action');
    }
    if (!ok) return JsonResponse.error(404, 'Objective not found');
    return JsonResponse.ok(_snapshot(request));
  }

  shelf.Response _growthGet(shelf.Request request) => JsonResponse.ok(_facade.growth(request.url.queryParameters['participant']));

  Future<shelf.Response> _growthPost(shelf.Request request) => handleGrowthPost(request: request, readJson: _json, facade: _facade);

  shelf.Response _growthReviewGet(shelf.Request request) => JsonResponse.ok(_facade.growthReviewBatch());

  Future<shelf.Response> _growthReviewPost(shelf.Request request) async {
    final body = await _json(request);
    await _facade.settleGrowthReview(
      apply: body['apply'] == true,
      rejected: [
        if (body['rejected'] is List)
          for (final r in body['rejected'] as List) r.toString(),
      ],
    );
    return JsonResponse.ok(_facade.growthReviewBatch());
  }

  Future<shelf.Response> _journalGet(shelf.Request request) async => JsonResponse.ok(await _facade.journalWeb.list(request.url.queryParameters['participant']));

  Future<shelf.Response> _journalPost(shelf.Request request) async {
    if (!_facade.journalEnabled) {
      return JsonResponse.error(409, 'Journal is off');
    }
    final body = await _json(request);
    final action = body['action']?.toString() ?? '';
    final participant = body['participant']?.toString() ?? request.url.queryParameters['participant'];
    const known = {'plant', 'edit', 'pin', 'retire', 'check', 'setSourcesHidden', 'restoreOrphanedSources'};
    if (!known.contains(action)) {
      return JsonResponse.badRequest('Unknown journal action: $action');
    }
    return JsonResponse.ok(await _facade.journalWeb.action(participant, action, body));
  }

  shelf.Response _journalReviewGet(shelf.Request request) => JsonResponse.ok(_facade.journalWeb.reviewBatch());

  Future<shelf.Response> _journalReviewPost(shelf.Request request) async {
    if (!_facade.journalEnabled) {
      return JsonResponse.error(409, 'Journal is off');
    }
    final body = await _json(request);
    return JsonResponse.ok(
      await _facade.journalWeb.settleReview(
        apply: body['apply'] == true,
        rejected: [
          if (body['rejected'] is List)
            for (final r in body['rejected'] as List) r.toString(),
        ],
        recapAccepted: body['recapAccepted'] is bool ? body['recapAccepted'] as bool : null,
      ),
    );
  }

  Future<shelf.Response> _memberRecovery(shelf.Request request) async {
    final body = await _json(request);
    final id = body['id'];
    if (id is! String || !await _facade.setMemberRecovery(id, body['recovery'])) {
      return JsonResponse.badRequest('a group member id and a recovery are required');
    }
    return JsonResponse.ok(_snapshot(request));
  }

  Future<Map<String, dynamic>> _json(shelf.Request request) async {
    try {
      return await RequestBody.readJsonMap(request);
    } catch (_) {
      return const {};
    }
  }
}
