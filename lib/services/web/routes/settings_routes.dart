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

import 'package:front_porch_ai/services/chat/existing_chats_offer.dart';
import 'package:front_porch_ai/services/web/facade/settings_facade.dart';
import 'package:front_porch_ai/services/web/util/util.dart';
import 'package:front_porch_ai/services/web/web_server_deps.dart';

class WebSettingsRoutes {
  WebSettingsRoutes(this._deps, Router router) : _facade = _deps.settingsFacade! {
    router.get('/api/settings', _get);
    router.post('/api/settings', _post);
    router.get('/api/settings/existing-chats', (shelf.Request r) async {
      final f = _featureFor(r.url.queryParameters['feature']);
      if (f == null) return JsonResponse.badRequest('unknown feature');
      if (_blockedByRealism(f)) return JsonResponse.ok({'count': 0});
      return JsonResponse.ok({'count': await _offer().countOff(f)});
    });
    router.post('/api/settings/existing-chats', (shelf.Request r) async {
      final body = await RequestBody.readJsonMap(r);
      final f = _featureFor(body['feature']?.toString());
      if (f == null) return JsonResponse.badRequest('unknown feature');
      if (!_allowed(f)) return JsonResponse.ok({'changed': 0});
      return JsonResponse.ok({'changed': await _offer().turnOn(f)});
    });
    router.get('/api/legacy-models', (shelf.Request r) async => JsonResponse.ok(await _facade.legacyModels()));
    router.post(
      '/api/legacy-models/reclaim',
      (shelf.Request r) async => JsonResponse.ok({'freedBytes': await _facade.reclaimLegacyModels()}),
    );
  }

  final WebServerDeps _deps;

  ExistingChatsFeature? _featureFor(String? name) => switch (name) {
    'afterglow' => ExistingChatsFeature.afterglow,
    'needs' => ExistingChatsFeature.needs,
    'realism' => ExistingChatsFeature.realism,
    _ => null,
  };

  bool _allowed(ExistingChatsFeature f) => existingChatsFeatureAllowed(_deps.storage.realismSettings, f);

  bool _blockedByRealism(ExistingChatsFeature f) =>
      f != ExistingChatsFeature.realism && !_deps.storage.realismSettings.realismAllowed;

  ExistingChatsOffer _offer() => ExistingChatsOffer(
    _deps.db,
    _facade.boundChat,
    cards: _deps.characterFacade?.cards,
    realism: _deps.storage.realismSettings,
  );
  final SettingsFacade _facade;

  Future<shelf.Response> _get(shelf.Request request) async => JsonResponse.ok(await _readWithLanguages());

  Future<shelf.Response> _post(shelf.Request request) async {
    Map<String, dynamic> body;
    try {
      body = await RequestBody.readJsonMap(request);
    } catch (_) {
      return JsonResponse.badRequest('Invalid JSON body');
    }
    final refused = _facade.refusal(body);
    if (refused != null) return JsonResponse.badRequest(refused);
    if (remoteCredentialWriteNeedsStepUp(body, currentRemoteApiUrl: _facade.currentRemoteApiUrl) ||
        workerCredentialWriteNeedsStepUp(body, currentWorkerRemoteApiUrl: _facade.currentWorkerRemoteApiUrl) ||
        workerPathWriteNeedsStepUp(
          body,
          currentWorkerModelPath: _facade.currentWorkerKoboldModelPath,
          currentWorkerKcppsPath: _facade.currentWorkerKoboldKcppsPath,
        ) ||
        searchApiKeyWriteNeedsStepUp(body) ||
        hfTokenWriteNeedsStepUp(body)) {
      final denied = await denyUnlessSteppedUp(auth: _deps.auth, body: body, request: request);
      if (denied != null) return denied;
    }
    await _facade.update(body);
    return JsonResponse.ok(await _readWithLanguages());
  }

  Future<Map<String, dynamic>> _readWithLanguages() async {
    await _facade.ensureReasoningResolved();
    final data = _facade.read();
    data['spellCheckLanguages'] = await _facade.spellCheckLanguages();
    return data;
  }
}
