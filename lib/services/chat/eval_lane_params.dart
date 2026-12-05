// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Fixed GenerationParams for the eval / clerk side lane. Not user-editable.
// Character mouth streams keep resolveMaxLength and the user's samplers.

import 'package:front_porch_ai/services/llm_service.dart';

const int kEvalLaneMaxLength = 4000;

const double kEvalLaneTemperature = 0.1;

const double kEvalLaneTopP = 0.5;

const double kEvalLaneRepeatPenalty = 1.15;

GenerationParams evalLaneParams({
  required String prompt,
  double repeatPenalty = kEvalLaneRepeatPenalty,
  bool salvageReasoning = true,
  int maxLength = kEvalLaneMaxLength,
  String? systemPrompt,
  List<Map<String, Object>>? chatMessages,
  List<String>? images,
  String? toolChoice,
  bool Function()? stillWantTools,
  String backendIdentity = '',
}) {
  return GenerationParams(
    prompt: prompt,
    maxLength: maxLength,
    minLength: 0,
    temperature: kEvalLaneTemperature,
    repeatPenalty: repeatPenalty,
    topP: kEvalLaneTopP,
    xtcProbability: 0.0,
    reasoningEnabled: false,
    reasoningMaxTokens: 0,
    salvageReasoning: salvageReasoning,
    stopSequences: const [],
    systemPrompt: systemPrompt,
    chatMessages: chatMessages,
    images: images,
    toolChoice: toolChoice,
    stillWantTools: stillWantTools,
    backendIdentity: backendIdentity,
  );
}
