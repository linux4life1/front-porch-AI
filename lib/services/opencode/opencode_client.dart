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
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'package:front_porch_ai/services/opencode/opencode_events.dart';

class OpenCodeHealth {
  const OpenCodeHealth({required this.healthy, required this.version});
  final bool healthy;
  final String version;
}

class OpenCodeSessionInfo {
  const OpenCodeSessionInfo({required this.id, this.title = ''});
  final String id;
  final String title;
}

class OpenCodeMessageInfo {
  const OpenCodeMessageInfo({required this.id, required this.role, this.agent = ''});
  final String id;
  final String role;
  final String agent;
}

class OpenCodeStreamClosed implements Exception {
  const OpenCodeStreamClosed();

  @override
  String toString() => 'OpenCode stopped before the turn finished.';
}

class OpenCodeClient {
  OpenCodeClient({required this.baseUri, this.directory, this.clientFactory});

  final Uri baseUri;
  final String? directory;
  final http.Client Function()? clientFactory;

  http.Client _newClient() => clientFactory?.call() ?? http.Client();

  Future<OpenCodeHealth> health() async {
    final client = _newClient();
    try {
      final resp = await client.get(_uri('/global/health')).timeout(const Duration(seconds: 2));
      if (resp.statusCode != 200) {
        return const OpenCodeHealth(healthy: false, version: '');
      }
      final json = jsonDecode(resp.body);
      if (json is! Map) {
        return const OpenCodeHealth(healthy: false, version: '');
      }
      return OpenCodeHealth(healthy: json['healthy'] == true, version: json['version']?.toString() ?? '');
    } finally {
      client.close();
    }
  }

  Future<OpenCodeSessionInfo> createSession({String? title, String? agent}) async {
    final client = _newClient();
    try {
      final resp = await client
          .post(_uri('/session'), headers: {'content-type': 'application/json'}, body: jsonEncode({'title': ?title, 'agent': ?agent}))
          .timeout(const Duration(seconds: 45));
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw StateError('OpenCode session create failed: ${resp.statusCode}');
      }
      final json = jsonDecode(resp.body);
      if (json is! Map) {
        throw StateError('OpenCode session create returned no id');
      }
      return OpenCodeSessionInfo(id: json['id']?.toString() ?? '', title: json['title']?.toString() ?? title ?? '');
    } finally {
      client.close();
    }
  }

  Future<OpenCodeSessionInfo?> getSession(String id) async {
    final client = _newClient();
    try {
      final resp = await client.get(_uri('/session/$id')).timeout(const Duration(seconds: 45));
      if (resp.statusCode < 200 || resp.statusCode >= 300) return null;
      final json = jsonDecode(resp.body);
      if (json is! Map || json['id']?.toString() != id) return null;
      return OpenCodeSessionInfo(id: id, title: json['title']?.toString() ?? '');
    } finally {
      client.close();
    }
  }

  Future<void> promptAsync({
    required String sessionId,
    required List<Map<String, dynamic>> parts,
    String? agent,
    String? system,
    String? providerID,
    String? modelID,
  }) async {
    final client = _newClient();
    try {
      final resp = await client.post(
        _uri('/session/$sessionId/prompt_async'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({
          'parts': parts,
          'agent': ?agent,
          'system': ?system,
          if (providerID != null && providerID.isNotEmpty && modelID != null && modelID.isNotEmpty) 'model': {'providerID': providerID, 'modelID': modelID},
        }),
      );
      if (resp.statusCode != 204 && (resp.statusCode < 200 || resp.statusCode >= 300)) {
        throw StateError('OpenCode prompt failed: ${resp.statusCode}');
      }
    } finally {
      client.close();
    }
  }

  Future<void> revert({required String sessionId, required String messageId}) async {
    final client = _newClient();
    try {
      final resp = await client.post(
        _uri('/session/$sessionId/revert'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({'messageID': messageId}),
      );
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw StateError('OpenCode revert failed: ${resp.statusCode}');
      }
    } finally {
      client.close();
    }
  }

  Future<void> unrevert(String sessionId) async {
    final client = _newClient();
    try {
      final resp = await client.post(_uri('/session/$sessionId/unrevert'));
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw StateError('OpenCode unrevert failed: ${resp.statusCode}');
      }
    } finally {
      client.close();
    }
  }

  Future<List<OpenCodeMessageInfo>> listMessages(String sessionId) async {
    final client = _newClient();
    try {
      final resp = await client.get(_uri('/session/$sessionId/message'));
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        return const [];
      }
      final json = jsonDecode(resp.body);
      if (json is! List) return const [];
      final out = <OpenCodeMessageInfo>[];
      for (final row in json) {
        if (row is! Map) continue;
        final info = row['info'];
        final map = info is Map ? info : row;
        final id = map['id']?.toString() ?? '';
        if (id.isEmpty) continue;
        out.add(OpenCodeMessageInfo(id: id, role: map['role']?.toString() ?? '', agent: map['agent']?.toString() ?? ''));
      }
      return out;
    } finally {
      client.close();
    }
  }

  Future<Map<String, dynamic>?> latestAssistant(String sessionId) async {
    final client = _newClient();
    try {
      final uri = _uri('/session/$sessionId/message');
      final resp = await client.get(uri.replace(queryParameters: {...uri.queryParameters, 'limit': '1'})).timeout(const Duration(seconds: 3));
      if (resp.statusCode != 200) return null;
      final rows = jsonDecode(resp.body);
      if (rows is! List || rows.isEmpty || rows.last is! Map) return null;
      final info = rows.last['info'];
      if (info is! Map<String, dynamic> || info['role'] != 'assistant' || info['sessionID'] != sessionId) return null;
      return info;
    } finally {
      client.close();
    }
  }

  Future<List<Object?>> fetchMessageDiff(String sessionId, String messageId) async {
    final client = _newClient();
    try {
      final uri = _uri('/session/$sessionId/diff');
      final response = await client.get(uri.replace(queryParameters: {...uri.queryParameters, 'messageID': messageId})).timeout(const Duration(seconds: 2));
      if (response.statusCode != 200) return const [];
      final value = jsonDecode(utf8.decode(response.bodyBytes));
      return value is List ? value : const [];
    } finally {
      client.close();
    }
  }

  Future<OpenCodeSessionTokens?> fetchSessionTokens(String sessionId) async {
    try {
      final info = await latestAssistant(sessionId);
      final event = openCodeEventFromJson({
        'type': 'message.updated',
        'properties': {'info': info},
      });
      return event is OpenCodeSessionTokens ? event : null;
    } catch (e) {
      debugPrint('[OpenCode] token totals unavailable for $sessionId: $e');
      return null;
    }
  }

  Future<void> patchConfig(Map<String, dynamic> config) async {
    final client = _newClient();
    try {
      final resp = await client.patch(_uri('/config'), headers: {'content-type': 'application/json'}, body: jsonEncode(config));
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw StateError('OpenCode config patch failed: ${resp.statusCode}');
      }
    } finally {
      client.close();
    }
  }

  Future<void> abort(String sessionId) async {
    final client = _newClient();
    try {
      await client.post(_uri('/session/$sessionId/abort'));
    } finally {
      client.close();
    }
  }

  Future<void> respondPermission({required String sessionId, required String permissionId, required String response}) async {
    await _postAction('/permission/$permissionId/reply', {'reply': response});
  }

  Future<void> answerQuestion(String requestId, List<List<String>>? answers) async {
    if (answers == null) {
      await _postAction('/question/$requestId/reject', {});
    } else {
      await _postAction('/question/$requestId/reply', {'answers': answers});
    }
  }

  Future<void> summarize(String sessionId, {required String providerId, required String modelId}) async {
    final response = await _postAction('/session/$sessionId/summarize', {'providerID': providerId, 'modelID': modelId, 'auto': false});
    if (jsonDecode(response.body) != true) throw StateError('OpenCode did not confirm compaction.');
  }

  Future<http.Response> _postAction(String path, Map<String, dynamic> payload) async {
    final client = _newClient();
    try {
      final response = await client.post(_uri(path), headers: {'content-type': 'application/json'}, body: jsonEncode(payload));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError('OpenCode action failed: ${response.statusCode}');
      }
      return response;
    } finally {
      client.close();
    }
  }

  Future<void> promptAndPump({
    required String sessionId,
    required List<Map<String, dynamic>> parts,
    required OpenCodeEventSink sink,
    String? agent,
    String? system,
    String? providerID,
    String? modelID,
  }) async {
    final client = _newClient();
    final idle = Completer<void>();
    idle.future.ignore();
    StreamSubscription<String>? sub;

    var sawUsage = false;
    var aborted = false;
    try {
      final req = http.Request('GET', _uri('/event'))..headers['accept'] = 'text/event-stream';
      final streamed = await client.send(req);
      final parser = OpenCodeSseParser();
      if (streamed.statusCode != 200) throw StateError('OpenCode event stream failed: ${streamed.statusCode}');
      final text = streamed.stream.transform(utf8.decoder);
      sub = text.listen(
        (chunk) {
          for (final event in parser.add(chunk)) {
            final sid = switch (event) {
              OpenCodeTextDelta(:final sessionId) => sessionId,
              OpenCodeToolEvent(:final sessionId) => sessionId,
              OpenCodeSessionIdle(:final sessionId) => sessionId,
              OpenCodePermissionAsked(:final sessionId) => sessionId,
              OpenCodeQuestionAsked(:final sessionId) => sessionId,
              OpenCodeTodoUpdated(:final sessionId) => sessionId,
              OpenCodeSessionTokens(:final sessionId) => sessionId,
              OpenCodeErrorEvent(:final sessionId) => sessionId,
            };
            if (idle.isCompleted || sid != sessionId) continue;
            if (event is OpenCodeSessionTokens) sawUsage = true;
            if (event is OpenCodeQuestionAsked && sink is! OpenCodeInteractionSink) {
              unawaited(
                answerQuestion(event.id, null).catchError((Object e) {
                  if (!idle.isCompleted) idle.completeError(e);
                }),
              );
              continue;
            }
            dispatchOpenCodeEvent(event, sink);
            if (event is OpenCodeErrorEvent && event.aborted) {
              aborted = true;
            }
            if (event is OpenCodeSessionIdle) idle.complete();
          }
        },
        onError: (Object e, StackTrace st) {
          if (!idle.isCompleted) idle.completeError(e, st);
        },
        onDone: () {
          if (idle.isCompleted) return;
          idle.completeError(const OpenCodeStreamClosed());
        },
      );
      await promptAsync(sessionId: sessionId, parts: parts, agent: agent, system: system, providerID: providerID, modelID: modelID);
      await idle.future;
      if (!sawUsage && !aborted) {
        final usage = await fetchSessionTokens(sessionId);
        if (usage != null) dispatchOpenCodeEvent(usage, sink);
      }
    } finally {
      await sub?.cancel();
      client.close();
    }
  }

  Uri _uri(String path) {
    return baseUri.replace(path: path, queryParameters: {if (directory != null && directory!.isNotEmpty) 'directory': directory});
  }
}
