// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf_router/shelf_router.dart';

import 'package:front_porch_ai/services/web/facade/facades.dart';
import 'package:front_porch_ai/services/web/util/util.dart';

class WebSpeedTestRoutes {
  WebSpeedTestRoutes(this._backend, Router router) {
    router.get('/api/backend/local-model/speed-test', _ask);
    router.post('/api/backend/local-model/speed-test', _start);
    router.post('/api/backend/local-model/speed-test/cancel', _cancel);
  }

  final BackendFacade _backend;

  Future<shelf.Response> _ask(shelf.Request r) async => JsonResponse.ok(await _backend.speedTestAsk());

  Future<shelf.Response> _start(shelf.Request r) async {
    final refused = await _backend.startSpeedTest();
    return JsonResponse.ok({'started': refused == null, 'refused': refused});
  }

  shelf.Response _cancel(shelf.Request r) {
    _backend.cancelSpeedTest();
    return JsonResponse.ok({'ok': true});
  }
}
