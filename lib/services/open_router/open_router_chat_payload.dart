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

import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/open_router/omlx_samplers.dart';
import 'package:front_porch_ai/services/reasoning_effort.dart';
import 'package:front_porch_ai/services/storage/settings/remote_api_key_vault.dart';

Map<String, dynamic> openRouterChatPayload(GenerationParams params, {required String apiUrl, required String modelName, required bool stream}) {
  final messages = params.openAiMessages;

  final strictOpenAi = remoteApiUrlIsStrictOpenAi(apiUrl);
  final leanXai = remoteApiUrlIsXai(apiUrl);
  final isTrustedRouter = remoteApiUrlIsTrustedRouter(apiUrl);
  final maxTokens = (params.salvageReasoning || params.mandatoryReasoningHeadroom) && reasoningCannotDisable(modelName)
      ? params.maxLength + kMandatoryReasoningThinkHeadroomTokens
      : params.maxLength;
  final payload = <String, dynamic>{
    'model': modelName,
    'stream': stream,
    'max_tokens': maxTokens,
    'temperature': params.temperature,
    'top_p': params.topP,
    'messages': messages,
    if (strictOpenAi)
      'frequency_penalty': params.repeatPenalty > 1.0 ? (params.repeatPenalty - 1.0).clamp(0.0, 2.0) : 0.0
    else if (!leanXai) ...{
      'repetition_penalty': params.repeatPenalty,
      'min_p': params.minP,
      if (params.topK > 0) 'top_k': params.topK,
      if (isOmlxApiUrl(apiUrl)) ...omlxSamplerFields(params),
    },
  };

  if (isTrustedRouter) {
    if (params.reasoningEnabled && params.reasoningEffort.isNotEmpty) {
      payload['reasoning_effort'] = wireReasoningEffort(modelName, params.reasoningEffort);
    }
  } else if (!leanXai && (params.reasoningEnabled || params.reasoningMaxTokens != null)) {
    final reasoning = <String, dynamic>{'enabled': params.reasoningEnabled};
    if (params.reasoningEnabled && params.reasoningEffort.isNotEmpty) {
      reasoning['effort'] = wireReasoningEffort(modelName, params.reasoningEffort);
    }
    if (params.reasoningMaxTokens != null) {
      final zeroOff = params.reasoningMaxTokens == 0 && reasoningCannotDisable(modelName);
      if (!zeroOff) {
        reasoning['max_tokens'] = params.reasoningMaxTokens;
      }
    }
    if (!params.reasoningEnabled) {
      reasoning['exclude'] = true;
      if (reasoningCannotDisable(modelName)) {
        reasoning.remove('enabled');
      }
      if (params.salvageReasoning) reasoning.remove('exclude');
    }
    if (reasoning.isNotEmpty) {
      payload['reasoning'] = reasoning;
    }
  }

  if (isLocalRemoteUrl(apiUrl)) {
    final thinkOn = params.reasoningEnabled && params.reasoningMaxTokens != 0;
    payload['chat_template_kwargs'] = {'enable_thinking': thinkOn};
    final budget = thinkingBudgetForRequest(model: modelName, thinkOn: thinkOn, reasoningMaxTokens: params.reasoningMaxTokens);
    if (budget != null) payload['thinking_budget'] = budget;
  }

  if (!leanXai && params.stopSequences != null && params.stopSequences!.isNotEmpty) {
    payload['stop'] = params.stopSequences!.take(4).toList();
  }
  return payload;
}

bool remoteApiUrlIsStrictOpenAi(String apiUrl) => apiUrl.contains('openai.com');

bool openRouterThinkingOffRejected({required String modelName, required int status, required GenerationParams params, required String err}) =>
    !reasoningCannotDisable(modelName) &&
    shouldFailoverToMandatoryReasoning(
      statusCode: status,
      askedToDisableThinking: askedToDisableThinking(reasoningEnabled: params.reasoningEnabled, reasoningMaxTokens: params.reasoningMaxTokens),
      errorMessage: err,
    );
