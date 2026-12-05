// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Guards for eval text streams: wall-clock, open-think dump, early JSON.

import 'package:front_porch_ai/services/chat/eval_json_merge.dart';
import 'package:front_porch_ai/utils/utils.dart';

const Duration kFusedEvalBudget = Duration(seconds: 75);

const int kEvalThinkDumpCharCap = 7000;

const int kEvalRecoveryMaxLength = 512;

int openThinkBodyChars(String raw) {
  if (raw.isEmpty) return 0;
  final canon = canonicalizeReasoning(raw);
  final openAt = canon.lastIndexOf('<think>');
  if (openAt < 0) return 0;
  final closeAt = canon.indexOf('</think>', openAt);
  if (closeAt >= 0) return 0;
  return canon.length - (openAt + '<think>'.length);
}

bool thinkDumpExceeded(String raw, {int cap = kEvalThinkDumpCharCap, String Function(String)? stripThink}) {
  if (openThinkBodyChars(raw) < cap) return false;
  final cleaned = stripThink != null ? stripThink(raw) : _stripClosedThink(raw);
  return parseEvalJsonObject(cleaned) == null;
}

String _stripClosedThink(String text) {
  var cleaned = canonicalizeReasoning(text).replaceAll(RegExp(r'<think>.*?</think>', dotAll: true), '').trim();
  final unclosed = cleaned.indexOf('<think>');
  if (unclosed >= 0) {
    cleaned = cleaned.substring(0, unclosed).trim();
  }
  return cleaned;
}

Duration remainingBudget(Stopwatch sw, Duration budget) {
  final left = budget - sw.elapsed;
  return left.isNegative ? Duration.zero : left;
}
