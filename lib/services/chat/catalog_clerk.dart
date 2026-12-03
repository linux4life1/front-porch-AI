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

import 'package:front_porch_ai/services/chat/eval_lane_params.dart';
import 'package:front_porch_ai/services/llm_service.dart';

const int kClerkMaxDispatchRounds = 3;

const int kClerkCollateCharCap = 7000;

const String kClerkToolResultHint =
    'Library clip — not the spoken reply. Call another tool if this is too '
    'thin or you need another page. Do not write the character\'s line.';

String? collateCatalogInjections(Iterable<String> parts) {
  final unique = <String>[];
  for (final raw in parts) {
    final t = raw.trim();
    if (t.isEmpty) continue;
    if (unique.contains(t)) continue;
    unique.add(t);
  }
  if (unique.isEmpty) return null;
  var joined = unique.join('\n\n');
  if (joined.length <= kClerkCollateCharCap) return joined;
  return joined.substring(0, kClerkCollateCharCap).trim();
}

GenerationParams clerkSideLaneParams(
  GenerationParams mouth, {
  List<Map<String, Object>>? messages,
  String? backendIdentity,
}) {
  return evalLaneParams(
    prompt: mouth.prompt,
    salvageReasoning: false,
    systemPrompt: mouth.systemPrompt,
    chatMessages: messages ?? mouth.chatMessages,
    images: mouth.images,
    toolChoice: mouth.toolChoice,
    stillWantTools: mouth.stillWantTools,
    backendIdentity: backendIdentity ?? mouth.backendIdentity,
  );
}

GenerationParams clerkFollowupParams(GenerationParams base, List<Map<String, Object>> messages) =>
    clerkSideLaneParams(base, messages: messages);

Map<String, Object> clerkAssistantToolCallMessage({
  required LlmToolCall call,
  required String callId,
  String text = '',
}) {
  return {
    'role': 'assistant',
    'content': text,
    'tool_calls': [
      {
        'id': callId,
        'type': 'function',
        'function': {'name': call.name, 'arguments': jsonEncode(call.arguments)},
      },
    ],
  };
}

Map<String, Object> clerkToolResultMessage({required String callId, required String clip}) {
  final body = clip.trim();
  return {
    'role': 'tool',
    'tool_call_id': callId,
    'content': body.isEmpty ? kClerkToolResultHint : '$kClerkToolResultHint\n\n$body',
  };
}

String clerkCallId(LlmToolCall call, int n) {
  final id = call.id.trim();
  if (id.isNotEmpty) return id;
  return 'clerk_$n';
}
