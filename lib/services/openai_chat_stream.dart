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
import 'package:http/http.dart' as http;
import 'package:front_porch_ai/services/chat/chat.dart' show kMaxLocalServerStops;
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/llm_tool_parsing.dart';
import 'package:front_porch_ai/services/openai_tool_payload.dart';
import 'package:front_porch_ai/services/openai_tool_stream.dart';
import 'package:front_porch_ai/services/reasoning_effort.dart';
import 'package:front_porch_ai/services/reasoning_stream_wrapper.dart';
import 'package:front_porch_ai/services/system_role_probe.dart';
import 'package:front_porch_ai/services/tool_choice_style_probe.dart';

Map<String, dynamic> _chatPayload(
  GenerationParams params, {
  required String modelName,
  required bool stream,
  bool foldSystemIntoUser = false,
  String? thinkingModelKey,
}) {
  final messages = <Map<String, Object>>[];
  final system = params.systemPrompt;
  final custom = params.chatMessages;
  if (custom != null && custom.isNotEmpty) {
    var list = custom;
    if (system != null && system.isNotEmpty) {
      if (!foldSystemIntoUser) {
        messages.add({'role': 'system', 'content': system});
      } else {
        final first = list.indexWhere((m) => m['role'] == 'user');
        if (first >= 0) {
          list = [...list];
          list[first] = {...list[first], 'content': foldSystemIntoUserContent(system, list[first]['content']!)};
        }
      }
    }
    messages.addAll(attachOpenAiImagesToLastUser(list, params.images));
  } else {
    var userContent = params.openAiUserContent;
    if (system != null && system.isNotEmpty) {
      if (foldSystemIntoUser) {
        userContent = foldSystemIntoUserContent(system, userContent);
      } else {
        messages.add({'role': 'system', 'content': system});
      }
    }
    messages.add({'role': 'user', 'content': userContent});
  }

  final payload = <String, dynamic>{
    'model': modelName,
    'stream': stream,
    'max_tokens': params.maxLength,
    'temperature': params.temperature,
    'top_p': params.topP,
    'messages': messages,
    'min_p': params.minP,
    'rep_pen': params.repeatPenalty,
    'rep_pen_range': params.repPenTokens,
    'xtc_threshold': params.xtcThreshold,
    'xtc_probability': params.xtcProbability,
    if (params.topK > 0) 'top_k': params.topK,
    if (params.dynatempRange != null) 'dynatemp_range': params.dynatempRange,
    if (params.dryMultiplier > 0) ...{
      'dry_multiplier': params.dryMultiplier,
      'dry_base': 1.75,
      'dry_allowed_length': 2,
      'dry_sequence_breakers': ['\n', ':', '"', '*'],
    },
    if (params.bannedPhrases != null && params.bannedPhrases!.isNotEmpty) 'banned_tokens': params.bannedPhrases,
  };

  final thinkOn = params.reasoningEnabled && params.reasoningMaxTokens != 0;
  payload['chat_template_kwargs'] = {'enable_thinking': thinkOn};
  payload['reasoning_effort'] = thinkOn ? (params.reasoningEffort.isEmpty ? 'low' : params.reasoningEffort) : 'none';
  final budget = thinkingBudgetForRequest(
    model: thinkingModelKey ?? modelName,
    thinkOn: thinkOn,
    reasoningMaxTokens: params.reasoningMaxTokens,
  );
  if (budget != null) payload['thinking_budget'] = budget;

  if (params.stopSequences != null && params.stopSequences!.isNotEmpty) {
    payload['stop'] = params.stopSequences!.take(kMaxLocalServerStops).toList();
  }
  if (params.onLogprobs != null) {
    payload['logprobs'] = true;
    payload['top_logprobs'] = kTopLogprobs;
  }
  return payload;
}

Future<LlmToolResponse?> postOpenAiChatWithTools(
  String baseUrl,
  GenerationParams params,
  List<Map<String, dynamic>> tools, {
  String modelName = 'koboldcpp',
  String? thinkingModelKey,
  bool foldSystemIntoUser = false,
  void Function(http.Client client)? registerClient,
  void Function()? onDone,
  String? toolChoice,
  ToolChoiceStyleProbe? styleProbe,
}) async {
  final client = http.Client();
  registerClient?.call(client);
  try {
    final identity = params.backendIdentity.isEmpty ? (thinkingModelKey ?? modelName) : params.backendIdentity;
    if (params.onChunk != null) {
      final thinkOn = params.reasoningEnabled && params.reasoningMaxTokens != 0;
      return await streamOpenAiChatToolsWithStyleRetry(
        identity: identity,
        tools: tools,
        toolChoice: toolChoice ?? params.toolChoice,
        basePayload: _chatPayload(
          params,
          modelName: modelName,
          stream: true,
          foldSystemIntoUser: foldSystemIntoUser,
          thinkingModelKey: thinkingModelKey,
        ),
        uri: Uri.parse('$baseUrl/v1/chat/completions'),
        headers: {'Content-Type': 'application/json'},
        client: client,
        wrapReasoning: thinkOn,
        salvage: params.salvageReasoning,
        onChunk: params.onChunk,
        probe: styleProbe,
      );
    }
    final response = await attachToolsWithStyleRetry(
      identity: identity,
      tools: tools,
      toolChoice: toolChoice ?? params.toolChoice,
      basePayload: _chatPayload(
        params,
        modelName: modelName,
        stream: false,
        foldSystemIntoUser: foldSystemIntoUser,
        thinkingModelKey: thinkingModelKey,
      ),
      probe: styleProbe,
      post: (payload) => client.post(
        Uri.parse('$baseUrl/v1/chat/completions'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      ),
    );
    if (response.statusCode == 429 || response.statusCode >= 500) {
      throw LlmToolTransportException('tool call HTTP ${response.statusCode} (server busy/unavailable)');
    }
    if (response.statusCode != 200) {
      debugPrint(
        '[OpenAiChat] Tool call rejected (HTTP ${response.statusCode}) â€” '
        'falling back to text transport',
      );
      return null;
    }
    if (RegExp(r'"finish_reason"\s*:\s*"length"').hasMatch(response.body)) {
      debugPrint('[OpenAiChat] tool call hit max_tokens (finish_reason=length)');
    }
    return parseOpenAiToolResponse(response.body);
  } catch (e) {
    debugPrint('[OpenAiChat] Tool call transport failure: $e');
    rethrow;
  } finally {
    onDone?.call();
    client.close();
  }
}

Stream<String> streamOpenAiChat(
  String baseUrl,
  GenerationParams params, {
  String modelName = 'koboldcpp',
  String? thinkingModelKey,
  bool foldSystemIntoUser = false,
  void Function(http.Client client)? registerClient,
  void Function()? onDone,
}) async* {
  final uri = Uri.parse('$baseUrl/v1/chat/completions');
  final payload = _chatPayload(
    params,
    modelName: modelName,
    stream: true,
    foldSystemIntoUser: foldSystemIntoUser,
    thinkingModelKey: thinkingModelKey,
  );

  final wrapper = ReasoningIngest(
    wrap: params.reasoningEnabled && params.reasoningMaxTokens != 0,
    salvage: params.salvageReasoning,
  );

  final request = http.Request('POST', uri);
  request.headers['Content-Type'] = 'application/json';
  request.body = jsonEncode(payload);

  final client = http.Client();
  registerClient?.call(client);

  try {
    final response = await client.send(request);

    if (response.statusCode != 200) {
      final body = await response.stream.bytesToString();
      String errorMsg = 'HTTP ${response.statusCode}';
      try {
        final errJson = jsonDecode(body);
        final err = errJson['error'];
        errorMsg = (err is Map ? err['message'] : err)?.toString() ?? errJson['message']?.toString() ?? errorMsg;
      } catch (_) { /* no-op */ }
      final raw = body.trim();
      throw Exception(
        'API error: $errorMsg'
        '${raw.isEmpty || raw == errorMsg ? '' : ' Â· ${raw.length > 400 ? raw.substring(0, 400) : raw}'}',
      );
    }

    String buffer = '';
    await for (final chunk in response.stream.transform(utf8.decoder)) {
      buffer += chunk;
      while (buffer.contains('\n')) {
        final idx = buffer.indexOf('\n');
        final line = buffer.substring(0, idx).trim();
        buffer = buffer.substring(idx + 1);
        if (line.isEmpty) continue;
        if (line == 'data: [DONE]' || line == 'data:[DONE]') {
          final tail = wrapper.finish();
          if (tail.isNotEmpty) yield tail;
          return;
        }
        if (!line.startsWith('data:')) continue;
        final data = line.startsWith('data: ') ? line.substring(6) : line.substring(5);
        try {
          final json = jsonDecode(data);
          final choice = json['choices']?[0];
          final logprobs = choice?['logprobs']?['content'];
          if (logprobs is List) params.onLogprobs?.call(logprobs);
          final delta = choice?['delta'];
          if (delta == null) continue;
          final reasoning = delta['reasoning_content'] ?? delta['reasoning'];
          if (reasoning != null && reasoning is String && reasoning.isNotEmpty) {
            final out = wrapper.onReasoning(reasoning);
            if (out.isNotEmpty) yield out;
            continue;
          }
          final content = delta['content'];
          if (content != null && content is String && content.isNotEmpty) {
            final out = wrapper.onContent(content);
            if (out.isNotEmpty) yield out;
          }
        } catch (_) { /* no-op */ }
      }
    }
    final tail = wrapper.finish();
    if (tail.isNotEmpty) yield tail;
  } finally {
    onDone?.call();
    client.close();
  }
}
