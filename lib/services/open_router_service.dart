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

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/open_router/open_router.dart';
import 'package:front_porch_ai/services/openai_completions_fallback.dart';
import 'package:front_porch_ai/services/openrouter_native_tools.dart';
import 'package:front_porch_ai/services/reasoning_effort.dart';
import 'package:front_porch_ai/services/reasoning_stream_wrapper.dart';
import 'package:front_porch_ai/services/remote_model_info.dart';
import 'package:front_porch_ai/services/remote_reachability.dart';

export 'package:front_porch_ai/services/remote_model_info.dart';

class OpenRouterService extends LLMService implements LlmApiEndpoint {
  String _apiUrl;
  String _apiKey;
  String _modelName;
  final RemoteApiHealth _health = RemoteApiHealth();

  final OpenRouterClients _clients = OpenRouterClients();

  http.Client Function()? get httpClientFactory => _health.httpClientFactory;
  set httpClientFactory(http.Client Function()? factory) => _health.httpClientFactory = factory;

  @override
  String get apiUrl => _apiUrl;
  String get apiKey => _apiKey;
  String get modelName => _modelName;
  RemoteReachability get reachability => _health.reachability;

  bool get isReachable => isConfigured && _health.isReachable;

  bool get _isLocalUrl => isLocalRemoteUrl(_apiUrl);

  bool _thinkingOffRejected(int status, GenerationParams params, String err) =>
      openRouterThinkingOffRejected(modelName: modelName, status: status, params: params, err: err);

  bool get isConfigured => _modelName.isNotEmpty && (_apiKey.isNotEmpty || _isLocalUrl);

  @override
  bool get isReady {
    if (!isConfigured) return false;
    if (reachability == RemoteReachability.unreachable) return false;
    return true;
  }

  @override
  String get backendName => 'Remote API';

  OpenRouterService({String apiUrl = 'https://openrouter.ai/api/v1', String apiKey = '', String modelName = ''})
    : _apiUrl = apiUrl,
      _apiKey = apiKey,
      _modelName = modelName {
    _health.onChanged = _emit;
  }

  void _emit() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      notifyListeners();
    });
  }

  bool configure({String? apiUrl, String? apiKey, String? modelName}) {
    var changed = false;
    var endpointChanged = false;
    if (apiUrl != null && apiUrl != _apiUrl) {
      _apiUrl = apiUrl;
      changed = true;
      endpointChanged = true;
    }
    if (apiKey != null && apiKey != _apiKey) {
      _apiKey = apiKey;
      changed = true;
      endpointChanged = true;
    }
    if (modelName != null && modelName != _modelName) {
      _modelName = modelName;
      changed = true;
    }
    if (endpointChanged) _health.reset();
    if (changed) _emit();
    return changed;
  }

  Future<void> refreshReachability() => _health.ping(apiUrl: _apiUrl, apiKey: _apiKey);

  void noteReachable({required String apiUrl, required String apiKey}) {
    if (apiUrl == _apiUrl && apiKey == _apiKey) _health.markReachable();
  }

  Future<String> testConnection({String? apiUrl, String? apiKey}) =>
      _health.testConnection(liveUrl: _apiUrl, liveKey: _apiKey, apiUrl: apiUrl, apiKey: apiKey);

  Future<List<RemoteModelInfo>> fetchAvailableModels({String? apiUrl, String? apiKey}) => fetchOpenAiModelCatalog(
    url: apiUrl ?? _apiUrl,
    key: apiKey ?? _apiKey,
    clientFactory: httpClientFactory,
    onReachable: noteReachable,
  );

  Future<LlmToolResponse?> generateStructuredJson(GenerationParams params, List<Map<String, dynamic>> tools) =>
      generateWithTools(params, tools);

  @override
  Future<LlmToolResponse?> generateWithTools(GenerationParams params, List<Map<String, dynamic>> tools) async {
    if (!isReady) return null;
    return sendOpenRouterToolCall(
      params: params,
      tools: tools,
      clients: _clients,
      clientFactory: httpClientFactory,
      apiUrl: _apiUrl,
      modelName: _modelName,
      backendName: backendName,
      headers: _chatHeaders,
      chatPayload: _chatPayload,
      retry: () => generateWithTools(params, tools),
    );
  }

  @visibleForTesting
  Map<String, dynamic> chatRequestPayload(GenerationParams params) => _chatPayload(params, stream: true);

  Map<String, dynamic> _chatPayload(GenerationParams params, {required bool stream}) =>
      openRouterChatPayload(params, apiUrl: _apiUrl, modelName: _modelName, stream: stream);

  Map<String, String> get _chatHeaders => {
    'Content-Type': 'application/json',
    ...remoteAuthHeaders(_apiKey),
    'HTTP-Referer': 'https://github.com/linux4life1/front-porch-AI',
    'X-Title': 'Front Porch AI',
  };

  Map<String, String> get chatRequestHeaders => _chatHeaders;

  @override
  Stream<String> generateStream(GenerationParams params, {int payloadRetries = 0}) async* {
    if (!isReady) {
      throw Exception('Remote API not configured. Please set API key and model.');
    }

    if (isRememberedCompletionsOnlyModel(_modelName)) {
      yield* _generateCompletionsStream(params);
      return;
    }

    final request = http.Request('POST', Uri.parse('$_apiUrl/chat/completions'));
    request.headers.addAll(_chatHeaders);
    request.body = jsonEncode(_chatPayload(params, stream: true));

    final client = httpClientFactory?.call() ?? http.Client();
    final owned = httpClientFactory == null;
    _clients.add(client, params);
    final wrapper = ReasoningIngest(wrap: params.reasoningEnabled, salvage: params.salvageReasoning);

    try {
      final response = await client.send(request);

      if (response.statusCode != 200) {
        final body = await response.stream.bytesToString();
        final errorMsg = openRouterApiErrorMessage(body, response.statusCode);
        if (payloadRetries < 1 && _thinkingOffRejected(response.statusCode, params, errorMsg)) {
          rememberMandatoryReasoning(modelName);
          debugPrint(
            '[RemoteAPI] $modelName cannot disable reasoning â€” retrying with '
            'Kimi salvage (remembered for this session)',
          );
          yield* generateStream(params, payloadRetries: payloadRetries + 1);
          return;
        }
        if (payloadRetries < 1 && learnReasoningEffortFromError(model: modelName, errorMessage: errorMsg, body: body)) {
          debugPrint(
            '[RemoteAPI] $modelName rejected reasoning.effort '
            '"${params.reasoningEffort}" â€” retrying with '
            '"${wireReasoningEffort(modelName, params.reasoningEffort)}" '
            '(remembered for this session)',
          );
          yield* generateStream(params, payloadRetries: payloadRetries + 1);
          return;
        }
        if (isChatCompletionsUnsupportedError(errorMsg)) {
          rememberCompletionsOnlyModel(_modelName);
          debugPrint(
            '[RemoteAPI] $_modelName is completions-only on this '
            'server â€” retrying /v1/completions',
          );
          yield* _generateCompletionsStream(params);
          return;
        }
        throw Exception(
          'API error: $errorMsg'
          '${body.trim().isEmpty || body.trim() == errorMsg ? '' : ' Â· ${body.length > 400 ? body.substring(0, 400) : body.trim()}'}',
        );
      }

      var emittedContent = false;
      var finishReasonLength = false;

      Iterable<String> ingestChoice(Object? rawChoice) sync* {
        if (rawChoice is! Map) return;
        if (rawChoice['finish_reason'] == 'length') {
          finishReasonLength = true;
          debugPrint(
            '[RemoteAPI] $modelName hit max_tokens '
            '(finish_reason=length) â€” response truncated',
          );
        }
        final delta = rawChoice['delta'];
        if (delta is! Map) return;
        final reasoning = delta['reasoning'] ?? delta['reasoning_content'];
        if (reasoning is String && reasoning.isNotEmpty) {
          final out = wrapper.onReasoning(reasoning);
          if (out.isNotEmpty) yield out;
          return;
        }
        final content = delta['content'];
        if (content is String && content.isNotEmpty) {
          if (contentDeltaCountsAsEmitted(content)) {
            emittedContent = true;
          }
          final out = wrapper.onContent(content);
          if (out.isNotEmpty) yield out;
        }
      }

      String buffer = '';
      streamLoop:
      await for (final chunk in response.stream.transform(utf8.decoder)) {
        buffer += chunk;

        while (buffer.contains('\n')) {
          final idx = buffer.indexOf('\n');
          final line = buffer.substring(0, idx).trim();
          buffer = buffer.substring(idx + 1);

          if (line.isEmpty) continue;
          if (line == 'data: [DONE]' || line == 'data:[DONE]') {
            break streamLoop;
          }
          if (!line.startsWith('data:')) continue;

          final data = line.startsWith('data: ') ? line.substring(6) : line.substring(5);
          try {
            final json = jsonDecode(data);
            for (final out in ingestChoice(json['choices']?[0])) {
              yield out;
            }
          } catch (_) { /* no-op */ }
        }
      }

      final remaining = buffer.trim();
      if (remaining.isNotEmpty && remaining.startsWith('data:')) {
        final data = remaining.startsWith('data: ') ? remaining.substring(6) : remaining.substring(5);
        if (data != '[DONE]') {
          try {
            final json = jsonDecode(data);
            for (final out in ingestChoice(json['choices']?[0])) {
              yield out;
            }
          } catch (_) { /* no-op */ }
        }
      }

      final tail = wrapper.finish();
      if (tail.isNotEmpty) yield tail;

      final askedOff = askedToDisableThinking(
        reasoningEnabled: params.reasoningEnabled,
        reasoningMaxTokens: params.reasoningMaxTokens,
      );
      final silentStarve = isSilentMandatoryReasoningStarve(
        finishReasonLength: finishReasonLength,
        emittedContent: emittedContent,
        askedToDisableThinking: askedOff,
      );
      if (silentStarve) {
        if (!reasoningCannotDisable(modelName)) {
          rememberMandatoryReasoning(modelName);
          debugPrint(
            '[RemoteAPI] $modelName silent mandatory-reasoning starve '
            '(finish_reason=length, no content) â€” remembered for this session',
          );
        }
        if (params.mandatoryReasoningHeadroom && payloadRetries < 1) {
          debugPrint(
            '[RemoteAPI] $modelName retrying once with think headroom '
            '(exclude stays on)',
          );
          yield* generateStream(params, payloadRetries: payloadRetries + 1);
          return;
        }
        if (params.mandatoryReasoningHeadroom) {
          throw SilentMandatoryReasoningStarveException(modelName);
        }
      }
    } finally {
      _clients.remove(client);
      if (owned) client.close();
    }
  }

  Stream<String> _generateCompletionsStream(GenerationParams params) async* {
    final payload = openAiCompletionsPayload(params, modelName: _modelName, stream: true);
    final client = http.Client();
    _clients.add(client, params);
    try {
      final response = await postOpenAiCompletions(
        apiUrl: _apiUrl,
        headers: _chatHeaders,
        payload: payload,
        client: client,
      );
      if (response.statusCode != 200) {
        final body = await response.stream.bytesToString();
        throw Exception('API error: ${openRouterApiErrorMessage(body, response.statusCode)}');
      }
      yield* parseCompletionsSse(response.stream);
    } finally {
      _clients.remove(client);
      client.close();
    }
  }

  @override
  void abortGeneration() => _clients.abortAll();
}
