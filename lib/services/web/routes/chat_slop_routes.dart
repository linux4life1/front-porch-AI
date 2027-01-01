// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:shelf/shelf.dart' as shelf;

import 'package:front_porch_ai/services/chat_service.dart';
import 'package:front_porch_ai/services/web/facade/chat/message_speech_ref.dart';
import 'package:front_porch_ai/services/web/facade/chat_facade.dart';
import 'package:front_porch_ai/services/web/util/util.dart';

Future<shelf.Response> handleSlopReroll(ChatFacade facade, shelf.Request request) async {
  final Map<String, dynamic> body;
  try {
    body = await RequestBody.readJsonMap(request);
  } catch (_) {
    return JsonResponse.badRequest('Expected a reply and passage.');
  }
  final chat = facade.chat;
  final ref = body['ref'];
  final text = body['text'];
  if (ref is! String || text is! String) return JsonResponse.badRequest('Expected a reply and passage.');
  final message = chat.messages.where((m) => messageSpeechRef(chat.currentSessionId, m) == ref).firstOrNull;
  if (message == null || message.displayText != text) {
    return JsonResponse.error(409, 'The reply changed. Check the current reply again.');
  }
  try {
    if (body['apply'] case final String id) {
      await chat.applyPhrase(message, id);
      return JsonResponse.ok({'applied': true});
    }
    final start = body['start'];
    final end = body['end'];
    if (start is! int || end is! int) return JsonResponse.badRequest('Choose a flagged passage.');
    final preview = await chat.rerollPhrase(message, text, start, end);
    return JsonResponse.ok({'id': preview.id, 'replacement': preview.replacement});
  } on SlopRerollError catch (e) {
    return JsonResponse.error(409, e.message);
  }
}

/// Store a local editing exception for the current session/speaker. Offsets and
/// speech ref are verified against the current displayed reply before writing.
Future<shelf.Response> handleSlopException(ChatFacade facade, shelf.Request request) async {
  final Map<String, dynamic> body;
  try {
    body = await RequestBody.readJsonMap(request);
  } catch (_) {
    return JsonResponse.badRequest('Expected an intentional phrase.');
  }
  final chat = facade.chat;
  final session = body['sessionId'];
  if (session is! String || session != chat.currentSessionId) {
    return JsonResponse.error(409, 'The chat changed. Open Slop Check again.');
  }
  try {
    if (body['action'] == 'remove') {
      final key = body['speakerKey'], phrase = body['phrase'];
      if (key is! String || phrase is! String || phrase.length > 256) {
        return JsonResponse.badRequest('Choose an intentional phrase.');
      }
      await chat.removeSlopIntentional(session, key, phrase);
    } else if (body['action'] == 'mark') {
      final ref = body['ref'], text = body['text'], start = body['start'], end = body['end'];
      if (ref is! String || text is! String || start is! int || end is! int) {
        return JsonResponse.badRequest('Choose a flagged passage.');
      }
      final message = chat.messages.where((m) => messageSpeechRef(chat.currentSessionId, m) == ref).firstOrNull;
      if (message == null) return JsonResponse.error(409, 'The reply changed. Check the current reply again.');
      await chat.markSlopIntentional(session, message, text, start, end);
    } else {
      return JsonResponse.badRequest('Expected mark or remove.');
    }
    return JsonResponse.ok({'exceptions': chat.slopExceptions.map((e) => e.toJson()).toList()});
  } on SlopRerollError catch (e) {
    return JsonResponse.error(409, e.message);
  }
}
