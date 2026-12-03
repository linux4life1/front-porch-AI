// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Slice 6: answering a suggested scene move over the relay. Its own file
// because chat_routes.dart sits one line under the 500-line ratchet and
// every slice-4/6 endpoint has to fit somewhere.

import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf_router/shelf_router.dart';

import 'package:front_porch_ai/services/chat_service.dart';
import 'package:front_porch_ai/services/web/facade/chat_facade.dart';
import 'package:front_porch_ai/services/web/util/util.dart';

import 'chat_skip_confirm_route.dart';

Future<shelf.Response> handlePlaceMint(ChatFacade facade, shelf.Request request) async {
  final Map<String, dynamic> body;
  try {
    body = await RequestBody.readJsonMap(request);
  } catch (_) {
    return JsonResponse.badRequest('Invalid JSON body');
  }
  final action = body['action']?.toString() ?? 'ignore';
  if (action == 'ignore') {
    facade.chat.ignoreMintedPlace();
    return JsonResponse.ok({'ok': true});
  }
  final result = await facade.chat.acceptMintedPlace(alsoMove: action == 'add_move');
  return JsonResponse.ok({'ok': result.ok, if (result.error != null) 'error': result.error});
}

void registerSceneLocationRoutes(Router router, ChatFacade facade, {void Function(shelf.Request)? dismissGuestPicker}) {
  router.post('/api/chat/place-move', (r) => handlePlaceMove(facade, r));
  router.post('/api/chat/place-mint', (r) => handlePlaceMint(facade, r));
  router.post('/api/chat/skip-confirm', (r) => handleSkipConfirm(facade, r));
}

shelf.Response handleDismissGuestPicker(ChatFacade facade) {
  facade.dismissGuestPicker();
  return JsonResponse.ok({'ok': true});
}

Future<shelf.Response> handlePlaceMove(ChatFacade facade, shelf.Request request) async {
  final Map<String, dynamic> body;
  try {
    body = await RequestBody.readJsonMap(request);
  } catch (_) {
    return JsonResponse.badRequest('Invalid JSON body');
  }
  await facade.answerPlaceMove(body['accept'] == true);
  return JsonResponse.ok({'ok': true});
}
