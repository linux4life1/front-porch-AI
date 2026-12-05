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

import 'package:front_porch_ai/services/llm_service.dart' show LlmRequestCancel, LlmToolResponse;

const int kScalarToolMaxTokens = 512;

const int kPingToolMaxTokens = 64;

const int kProseToolMaxTokens = 4000;

const double kScalarToolRepeatPenalty = 1.0;

const double kProseToolRepeatPenalty = 1.15;

bool preferTextEvalsOff() => false;

int passEpochNeverStale() => 0;

class ToolEvalSpec {
  final String prompt;
  final List<Map<String, dynamic>> tools;

  final String? toolChoice;
  final int maxLength;
  final double repeatPenalty;
  final void Function(String chunk)? onChunk;

  final LlmRequestCancel? cancel;

  const ToolEvalSpec({
    required this.prompt,
    required this.tools,
    this.toolChoice,
    this.maxLength = kProseToolMaxTokens,
    this.repeatPenalty = kProseToolRepeatPenalty,
    this.onChunk,
    this.cancel,
  });
}

typedef FireToolEval = Future<LlmToolResponse?> Function(ToolEvalSpec spec);

typedef LegacyFireToolEval = Future<LlmToolResponse?> Function(String prompt, List<Map<String, dynamic>> tools);

Future<LlmToolResponse?> invokeToolEval(Object fireToolEval, ToolEvalSpec spec) async {
  if (fireToolEval is FireToolEval) return fireToolEval(spec);
  if (fireToolEval is LegacyFireToolEval) {
    return fireToolEval(spec.prompt, spec.tools);
  }
  final fn = fireToolEval as Function;
  try {
    final r = Function.apply(fn, [spec]);
    return await (r as Future<LlmToolResponse?>);
  } catch (_) {
    final r = Function.apply(fn, [spec.prompt, spec.tools]);
    return await (r as Future<LlmToolResponse?>);
  }
}
