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

import 'package:flutter/foundation.dart';

class LlmRequestCancel {
  final Completer<void> _done = Completer<void>();

  bool get isCancelled => _done.isCompleted;

  Future<void> get whenCancelled => _done.future;

  void cancel() {
    if (!_done.isCompleted) _done.complete();
  }
}

const kTopLogprobs = 5;

class GenerationParams {
  final String prompt;
  final int maxLength;
  final int minLength;
  final double temperature;
  final double repeatPenalty;
  final double topP;
  final double minP;
  final int repPenTokens;
  final double? dynatempRange;
  final double xtcThreshold;
  final double xtcProbability;
  final List<String>? stopSequences;
  final bool reasoningEnabled;
  final String reasoningEffort;

  final int? reasoningMaxTokens;

  final bool salvageReasoning;

  final bool mandatoryReasoningHeadroom;

  final List<String>? bannedPhrases;

  final int topK;

  final double dryMultiplier;

  final String? systemPrompt;

  final String? grammar;

  final bool banEosToken;

  final bool trimStop;

  final List<String>? images;

  final String? toolChoice;

  final void Function(String chunk)? onChunk;

  final bool Function()? stillWantTools;

  final bool Function()? stillWant;

  final LlmRequestCancel? cancel;

  final String backendIdentity;

  final List<Map<String, Object>>? chatMessages;

  final String? kvChat;

  /// Cache identity only; never changes the content of a speaker's prompt.
  final String? kvActor;
  final int kvActorCount;

  final void Function(List<Object?> tokens)? onLogprobs;

  const GenerationParams({
    required this.prompt,
    this.maxLength = 200,
    this.minLength = 0,
    this.temperature = 0.7,
    this.repeatPenalty = 1.1,
    this.topP = 0.9,
    this.minP = 0.0,
    this.topK = 0,
    this.dryMultiplier = 0.0,
    this.repPenTokens = 64,
    this.dynatempRange,
    this.xtcThreshold = 0.1,
    this.xtcProbability = 0.0, // 0 = off (samplers are delivered now)
    this.stopSequences,
    this.reasoningEnabled = false,
    this.reasoningEffort = 'medium',
    this.reasoningMaxTokens,
    this.salvageReasoning = false,
    this.mandatoryReasoningHeadroom = false,
    this.bannedPhrases,
    this.systemPrompt,
    this.grammar,
    this.banEosToken = false,
    this.trimStop = true,
    this.images,
    this.toolChoice,
    this.onChunk,
    this.stillWantTools,
    this.stillWant,
    this.cancel,
    this.backendIdentity = '',
    this.chatMessages,
    this.kvChat,
    this.kvActor,
    this.kvActorCount = 1,
    this.onLogprobs,
  });

  List<Map<String, Object>> get openAiMessages {
    final custom = chatMessages;
    final messages = <Map<String, Object>>[];
    final system = systemPrompt;
    if (system != null && system.isNotEmpty) {
      messages.add({'role': 'system', 'content': system});
    }
    if (custom != null && custom.isNotEmpty) {
      messages.addAll(custom);
      return attachOpenAiImagesToLastUser(messages, images);
    }
    messages.add({'role': 'user', 'content': openAiUserContent});
    return messages;
  }

  Object get openAiUserContent {
    final imgs = images;
    if (imgs == null || imgs.isEmpty) return prompt;
    return openAiContentWithImages(prompt, imgs);
  }
}

class SilentMandatoryReasoningStarveException implements Exception {
  const SilentMandatoryReasoningStarveException(this.model);
  final String model;
  @override
  String toString() =>
      'API error: $model used hidden reasoning until max_tokens with no '
      'content. Retried once with think headroom; still empty.';
}

List<Map<String, Object>> attachOpenAiImagesToLastUser(List<Map<String, Object>> messages, List<String>? images) {
  if (images == null || images.isEmpty) return messages;
  for (var i = messages.length - 1; i >= 0; i--) {
    if (messages[i]['role'] != 'user') continue;
    final next = List<Map<String, Object>>.of(messages);
    next[i] = {...messages[i], 'content': openAiContentWithImages(messages[i]['content'], images)};
    return next;
  }
  return messages;
}

Object openAiContentWithImages(Object? content, List<String> images) {
  if (images.isEmpty) return content ?? '';
  final imageParts = [
    for (final img in images)
      {
        'type': 'image_url',
        'image_url': {'url': 'data:image/png;base64,$img'},
      },
  ];
  if (content is List) {
    return [...content, ...imageParts];
  }
  return [
    {'type': 'text', 'text': content is String ? content : '${content ?? ''}'},
    ...imageParts,
  ];
}

class LlmToolCall {
  final String name;
  final Map<String, dynamic> arguments;

  final String id;

  const LlmToolCall({required this.name, required this.arguments, this.id = ''});
}

class LlmTokenUsage {
  const LlmTokenUsage({this.promptTokens, this.completionTokens, this.totalTokens});

  final int? promptTokens;
  final int? completionTokens;
  final int? totalTokens;

  int? get usedTokens {
    if (totalTokens != null && totalTokens! > 0) return totalTokens;
    if (promptTokens == null && completionTokens == null) return null;
    return (promptTokens ?? 0) + (completionTokens ?? 0);
  }
}

class LlmToolResponse {
  final List<LlmToolCall> calls;
  final String text;

  final String reasoning;

  final int? promptTokens;
  final int? completionTokens;
  final int? totalTokens;

  final String? finishReason;

  const LlmToolResponse({
    required this.calls,
    required this.text,
    this.reasoning = '',
    this.promptTokens,
    this.completionTokens,
    this.totalTokens,
    this.finishReason,
  });

  bool get isUnusableNativeToolCall => calls.isEmpty && finishReason == 'tool_calls';

  int? get usedTokens => LlmTokenUsage(promptTokens: promptTokens, completionTokens: completionTokens, totalTokens: totalTokens).usedTokens;
}

abstract interface class LlmApiEndpoint {
  String get apiUrl;
}

abstract class LLMService extends ChangeNotifier {
  Stream<String> generateStream(GenerationParams params);

  Future<LlmToolResponse?> generateWithTools(GenerationParams params, List<Map<String, dynamic>> tools) async => null;

  void abortGeneration() {}

  bool dropStoppedReplies() => false;

  bool get isReady;

  String get backendName;
}

bool looksLikeBackendUnreachable(Object error) {
  final s = error.toString();
  return s.contains('SocketException') ||
      s.contains('Connection refused') ||
      s.contains('refused the network connection') ||
      s.contains('errno = 61') ||
      s.contains('Connection closed before full header') ||
      (s.contains('ClientException') && s.contains('closed'));
}

class LlmToolTransportException implements Exception {
  final String message;

  LlmToolTransportException(this.message);

  @override
  String toString() => message;
}

bool isToolTransportFailure(Object error) =>
    error is TimeoutException ||
    error is LlmToolTransportException ||
    looksLikeBackendUnreachable(error) ||
    error.toString().contains('Client is already closed');

class LlmUnavailableException implements Exception {
  final String message;

  LlmUnavailableException(this.message);

  @override
  String toString() => message;
}
