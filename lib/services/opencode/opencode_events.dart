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

import 'dart:convert';

import 'package:flutter/foundation.dart';

sealed class OpenCodeBusEvent {
  const OpenCodeBusEvent();
}

class OpenCodeTextDelta extends OpenCodeBusEvent {
  const OpenCodeTextDelta({required this.sessionId, required this.delta, this.messageId = '', this.thinking = false});
  final String sessionId;
  final String messageId;
  final String delta;
  final bool thinking;
}

class OpenCodeToolEvent extends OpenCodeBusEvent {
  const OpenCodeToolEvent({
    required this.sessionId,
    required this.name,
    required this.detail,
    required this.ok,
    this.pending = false,
    this.callId = '',
    this.input = const {},
    this.metadata = const {},
    this.messageId = '',
  });
  final String sessionId;
  final String name;
  final String detail;
  final bool ok;
  final bool pending;
  final String callId;
  final Map<String, dynamic> input;
  final Map<String, dynamic> metadata;
  final String messageId;
}

class OpenCodeSessionIdle extends OpenCodeBusEvent {
  const OpenCodeSessionIdle(this.sessionId);
  final String sessionId;
}

class OpenCodePermissionAsked extends OpenCodeBusEvent {
  final String callId;
  const OpenCodePermissionAsked({
    this.callId = '',
    required this.permissionId,
    required this.sessionId,
    required this.permission,
    required this.patterns,
  });
  final String permissionId;
  final String sessionId;
  final String permission;
  final List<String> patterns;
}

class OpenCodeQuestionAsked extends OpenCodeBusEvent {
  const OpenCodeQuestionAsked(this.sessionId, this.id, this.questions);
  final String sessionId;
  final String id;
  final List<Map<String, dynamic>> questions;
}

abstract interface class OpenCodeInteractionSink {
  void onQuestionAsked(OpenCodeQuestionAsked event);
  void onCompletedTool(OpenCodeToolEvent event);
}

class OpenCodeTodoItem {
  const OpenCodeTodoItem({required this.content, required this.status, required this.priority});
  final String content;
  final String status;
  final String priority;
}

class OpenCodeTodoUpdated extends OpenCodeBusEvent {
  const OpenCodeTodoUpdated({required this.sessionId, required this.todos});
  final String sessionId;
  final List<OpenCodeTodoItem> todos;
}

class OpenCodeSessionTokens extends OpenCodeBusEvent {
  const OpenCodeSessionTokens({required this.sessionId, required this.promptTokens, required this.outputTokens});
  final String sessionId;
  final int promptTokens;
  final int outputTokens;
}

class OpenCodeErrorEvent extends OpenCodeBusEvent {
  const OpenCodeErrorEvent({required this.message, this.sessionId = '', this.name = '', this.aborted = false});
  final String sessionId;
  final String message;
  final String name;
  final bool aborted;
}

bool openCodeErrorIsAbort({required String name, required String message}) {
  final blob = '$name $message'.toLowerCase();
  if (blob.contains('messageabortederror') || blob.contains('aborterror')) {
    return true;
  }
  final m = message.trim().toLowerCase();
  return m == 'aborted' || m == 'the operation was aborted.';
}

abstract class OpenCodeEventSink {
  void onTextDelta(String delta, {String messageId = '', bool thinking = false});
  void onTool({required String name, required String detail, required bool ok, bool pending = false, String callId = ''});
  void onPermissionAsk(OpenCodePermissionAsked ask);
  void onTodo(List<OpenCodeTodoItem> todos);
  void onIdle();
  void onError(String message);
  void onTokens({required int promptTokens, required int outputTokens});
}

abstract interface class OpenCodeToolInputSink {
  void onToolInput(OpenCodeToolEvent event);
}

abstract interface class OpenCodeToolMessageSink {
  void onToolMessage(String messageId);
}

void dispatchOpenCodeEvent(OpenCodeBusEvent event, OpenCodeEventSink sink) {
  switch (event) {
    case OpenCodeTextDelta(:final delta, :final messageId, :final thinking):
      if (delta.isNotEmpty) {
        sink.onTextDelta(delta, messageId: messageId, thinking: thinking);
      }
    case OpenCodeQuestionAsked():
      if (sink case final OpenCodeInteractionSink s) s.onQuestionAsked(event);
    case OpenCodeToolEvent():
      if (sink case final OpenCodeToolInputSink input) input.onToolInput(event);
      if (sink case final OpenCodeInteractionSink s when event.ok) s.onCompletedTool(event);
      if (sink case final OpenCodeToolMessageSink m when event.messageId.isNotEmpty) {
        m.onToolMessage(event.messageId);
      }
      sink.onTool(name: event.name, detail: event.detail, ok: event.ok, pending: event.pending, callId: event.callId);
    case OpenCodePermissionAsked():
      sink.onPermissionAsk(event);
    case OpenCodeTodoUpdated(:final todos):
      sink.onTodo(todos);
    case OpenCodeSessionIdle():
      sink.onIdle();
    case OpenCodeSessionTokens(:final promptTokens, :final outputTokens):
      sink.onTokens(promptTokens: promptTokens, outputTokens: outputTokens);
    case OpenCodeErrorEvent(:final message, :final aborted):
      if (!aborted) sink.onError(message);
  }
}

List<OpenCodeBusEvent> parseOpenCodeSse(String raw, {Map<String, bool>? thinkByPart}) {
  final out = <OpenCodeBusEvent>[];
  final blocks = raw.replaceAll('\r\n', '\n').split('\n\n');
  for (final block in blocks) {
    final dataLines = <String>[];
    for (final line in block.split('\n')) {
      if (line.startsWith('data:')) {
        dataLines.add(line.substring(5).trimLeft());
      }
    }
    if (dataLines.isEmpty) continue;
    final payload = dataLines.join('\n');
    if (payload.isEmpty || payload == '[DONE]') continue;
    try {
      final json = jsonDecode(payload);
      Map<String, dynamic>? map;
      if (json is Map<String, dynamic>) {
        map = json;
      } else if (json is Map) {
        map = Map<String, dynamic>.from(json);
      }
      if (map == null) continue;
      final event = openCodeEventFromJson(map, thinkByPart: thinkByPart);
      if (event != null) out.add(event);
    } catch (e) {
      debugPrint('[OpenCode] skipped unreadable event: $e');
    }
  }
  return out;
}

OpenCodeBusEvent? openCodeEventFromJson(Map<String, dynamic> json, {Map<String, bool>? thinkByPart}) {
  final type = json['type']?.toString() ?? '';
  final props = json['properties'];
  final data = json['data'];
  Map<String, dynamic> map;
  if (props is Map) {
    map = Map<String, dynamic>.from(props);
  } else if (data is Map) {
    map = Map<String, dynamic>.from(data);
  } else {
    map = json;
  }
  switch (type) {
    case 'message.part.delta':
      final partId = map['partID']?.toString() ?? '';
      final field = map['field']?.toString().toLowerCase() ?? 'text';
      final fieldThink = field == 'reasoning' || field == 'thinking';
      final think = thinkByPart?[partId] ?? fieldThink;
      if (!think && field != 'text' && !fieldThink) return null;
      return OpenCodeTextDelta(
        sessionId: map['sessionID']?.toString() ?? '',
        messageId: map['messageID']?.toString() ?? '',
        delta: map['delta']?.toString() ?? '',
        thinking: think,
      );
    case 'message.part.updated':
      return _partUpdated(map, thinkByPart);
    case 'session.idle':
      return OpenCodeSessionIdle(map['sessionID']?.toString() ?? '');
    case 'message.updated':
      final info = map['info'];
      if (info is! Map || info['role'] != 'assistant') return null;
      return _stepTokens(info, info['sessionID'] ?? map['sessionID']);
    case 'permission.asked':
    case 'permission.v2.asked':
      return _permissionAsked(map);
    case 'question.asked':
      final id = map['id'];
      final sid = map['sessionID'];
      final questions = map['questions'];
      if (sid is! String || id is! String || !id.startsWith('que') || questions is! List) return null;
      return OpenCodeQuestionAsked(sid, id, questions.whereType<Map<String, dynamic>>().toList());
    case 'todo.updated':
      return OpenCodeTodoUpdated(
        sessionId: map['sessionID']?.toString() ?? '',
        todos: [
          for (final t in map['todos'] as List? ?? const [])
            if (t is Map)
              OpenCodeTodoItem(
                content: t['content']?.toString() ?? '',
                status: t['status']?.toString() ?? 'pending',
                priority: t['priority']?.toString() ?? 'medium',
              ),
        ],
      );
    case 'session.error':
      return _sessionError(map);
    default:
      return null;
  }
}

int _asTokenCount(dynamic v) {
  final count = v is num && v.isFinite ? v.round() : int.tryParse(v?.toString() ?? '');
  return count != null && count > 0 ? count : 0;
}

// Match OpenCode's session/overflow.ts. Session totals accumulate across
// requests, while the context window belongs to just the latest step.
OpenCodeSessionTokens? _stepTokens(Map step, Object? sessionId) {
  if (sessionId is! String || sessionId.isEmpty) return null;
  final tokens = step['tokens'];
  if (tokens is! Map) return null;
  final total = _asTokenCount(tokens['total']);
  final cache = tokens['cache'];
  final cached = cache is Map ? _asTokenCount(cache['read']) + _asTokenCount(cache['write']) : 0;
  final prompt = _asTokenCount(tokens['input']) + cached;
  final used = total > 0 ? total : prompt + _asTokenCount(tokens['output']);
  if (used == 0) return null;
  final input = prompt.clamp(0, used);
  return OpenCodeSessionTokens(sessionId: sessionId, promptTokens: input, outputTokens: used - input);
}

OpenCodeErrorEvent _sessionError(Map<String, dynamic> map) {
  final sessionId = map['sessionID']?.toString() ?? '';
  final err = map['error'];
  if (err is Map) {
    final name = err['name']?.toString() ?? '';
    final data = err['data'];
    var message = '';
    if (data is Map) {
      message = data['message']?.toString() ?? '';
    }
    if (message.isEmpty) message = err['message']?.toString() ?? '';
    if (message.isEmpty) {
      message = name.isEmpty ? 'session error' : name;
    }
    return OpenCodeErrorEvent(
      sessionId: sessionId,
      name: name,
      message: message,
      aborted: openCodeErrorIsAbort(name: name, message: message),
    );
  }
  final raw = err?.toString() ?? 'session error';
  return OpenCodeErrorEvent(
    sessionId: sessionId,
    message: raw,
    aborted: openCodeErrorIsAbort(name: '', message: raw),
  );
}

OpenCodePermissionAsked? _permissionAsked(Map<String, dynamic> map) {
  final nested = map['data'];
  final inner = nested is Map ? Map<String, dynamic>.from(nested) : map;
  var id = inner['id']?.toString() ?? '';
  if (!id.startsWith('per')) {
    id = inner['requestID']?.toString() ?? map['requestID']?.toString() ?? '';
  }
  if (!id.startsWith('per')) return null;
  final patterns = inner['patterns'] ?? inner['resources'] ?? map['patterns'];
  return OpenCodePermissionAsked(
    permissionId: id,
    callId: inner['tool'] is Map ? inner['tool']['callID']?.toString() ?? '' : '',
    sessionId: inner['sessionID']?.toString() ?? '',
    permission: inner['permission']?.toString() ?? inner['action']?.toString() ?? '',
    patterns: [for (final p in patterns as List? ?? const []) p.toString()],
  );
}

OpenCodeBusEvent? _partUpdated(Map<String, dynamic> map, Map<String, bool>? thinkByPart) {
  final part = map['part'];
  if (part is! Map) return null;
  final partType = part['type']?.toString() ?? '';
  final partId = part['id']?.toString() ?? '';
  final messageId = part['messageID']?.toString() ?? map['messageID']?.toString() ?? '';
  final sessionId = (part['sessionID'] ?? map['sessionID'])?.toString() ?? '';
  if (partType == 'step-finish') return _stepTokens(part, sessionId);
  if (partType == 'reasoning' || partType == 'thinking') {
    if (partId.isNotEmpty) thinkByPart?[partId] = true;
    final delta = map['delta']?.toString() ?? '';
    final text = delta.isNotEmpty ? delta : (part['text']?.toString() ?? part['delta']?.toString() ?? '');
    if (text.isEmpty) return null;
    return OpenCodeTextDelta(sessionId: sessionId, messageId: messageId, delta: text, thinking: true);
  }
  if (partType == 'text') {
    if (partId.isNotEmpty) thinkByPart?[partId] = false;
    final delta = map['delta']?.toString() ?? '';
    if (delta.isEmpty) return null;
    return OpenCodeTextDelta(sessionId: sessionId, messageId: messageId, delta: delta, thinking: false);
  }
  return _toolFromPart(map, sessionId);
}

OpenCodeToolEvent? _toolFromPart(Map<String, dynamic> map, String sessionId) {
  final part = map['part'];
  if (part is! Map) return null;
  final partType = part['type']?.toString() ?? '';
  if (partType != 'tool') return null;
  final state = part['state'];
  final status = state is Map ? state['status']?.toString() ?? '' : state?.toString() ?? '';
  final pending = status == 'pending' || status == 'running';
  final ok = status == 'completed' || status == 'success';
  final input = state is Map && state['input'] is Map ? Map<String, dynamic>.from(state['input']) : <String, dynamic>{};
  final action = input['command'] ?? input['filePath'];
  final detail = state is Map ? (state['error'] ?? state['title'] ?? action ?? state['output'] ?? status).toString() : status;
  return OpenCodeToolEvent(
    sessionId: sessionId,
    name: part['tool']?.toString() ?? 'tool',
    detail: detail,
    ok: ok,
    pending: pending,
    input: input,
    metadata: state is Map && state['metadata'] is Map ? Map<String, dynamic>.from(state['metadata']) : const {},
    callId: part['callID']?.toString() ?? '',
    messageId: part['messageID']?.toString() ?? map['messageID']?.toString() ?? '',
  );
}

class OpenCodeSseParser {
  String _buf = '';
  final _thinkByPart = <String, bool>{};

  List<OpenCodeBusEvent> add(String chunk) {
    _buf += chunk.replaceAll('\r\n', '\n');
    final out = <OpenCodeBusEvent>[];
    while (true) {
      final idx = _buf.indexOf('\n\n');
      if (idx < 0) break;
      final block = _buf.substring(0, idx);
      _buf = _buf.substring(idx + 2);
      out.addAll(parseOpenCodeSse('$block\n\n', thinkByPart: _thinkByPart));
    }
    return out;
  }
}
