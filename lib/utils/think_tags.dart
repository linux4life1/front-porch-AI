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

import 'package:front_porch_ai/utils/reasoning_markers.dart';

String closeOpenThink(String text) {
  text = canonicalizeReasoning(text);
  final lower = text.toLowerCase();
  if (lower.lastIndexOf('<think>') > lower.lastIndexOf('</think>')) {
    return '$text\n</think>\n';
  }
  return text;
}

String resolveMouthSpeech(String raw, {bool retainThoughts = false}) {
  final closed = closeOpenThink(raw);
  if (retainThoughts) return closed;
  final source = canonicalizeReasoning(raw);
  final lower = source.toLowerCase();
  if (lower.lastIndexOf('<think>') > lower.lastIndexOf('</think>')) {
    return closed;
  }
  final parts = splitMessageForEdit(closed);
  if (parts.body.trim().isNotEmpty) return closed;
  final lifted = parts.thinking.trim();
  if (lifted.isEmpty) return closed.trim();
  if (!looksLikeParkedSpeech(lifted)) return closed;
  return lifted;
}

const int kLiftThinkMaxChars = 800;

bool looksLikeParkedSpeech(String thought) {
  final t = thought.trim();
  if (t.isEmpty || t.length > kLiftThinkMaxChars) return false;
  final paragraphs = t
      .split(RegExp(r'\n\s*\n')) .where((p) => p.trim().isNotEmpty);
  return paragraphs.length <= 2;
}

String stripThinkTags(String text) {
  final source = canonicalizeReasoning(text);
  return source
      .replaceAll(
        RegExp(r'<think>.*?</think>', caseSensitive: false, dotAll: true), '',
      ) .replaceAll(RegExp(r'<think>.*$', caseSensitive: false, dotAll: true), '') .replaceAll(RegExp(r'</think>\s*', caseSensitive: false), '') .trim();
}

typedef MessageEditParts = ({String thinking, String body});

MessageEditParts splitMessageForEdit(String text) {
  text = canonicalizeReasoning(text);
  final closed = RegExp(
    r'<think>([\s\S]*?)</think>\s*', caseSensitive: false,
  ).firstMatch(text);
  if (closed != null) {
    final thinking = (closed.group(1) ?? '').trim();
    final body = (text.substring(0, closed.start) + text.substring(closed.end));
    return (thinking: thinking, body: body);
  }
  final open = RegExp(
    r'<think>([\s\S]*)$', caseSensitive: false,
  ).firstMatch(text);
  if (open != null) {
    final thinking = (open.group(1) ?? '').trim();
    final body = text.substring(0, open.start);
    return (thinking: thinking, body: body);
  }
  final orphanClose = RegExp(r'</think>\s*', caseSensitive: false);
  if (orphanClose.hasMatch(text)) {
    return (thinking: '', body: text.replaceAll(orphanClose, ''));
  }
  return (thinking: '', body: text);
}

String joinMessageEdit({required String thinking, required String body}) {
  final t = thinking.trim();
  if (t.isEmpty) return body;
  final prefix = '<think>\n$t\n</think>\n';
  return body.isEmpty ? prefix.trimRight() : '$prefix$body';
}

String stripThinkBlocks(String raw) {
  raw = canonicalizeReasoning(raw);
  const open = r'<(?:think|thinking|thnk|thik|tink|thin|hink|ink)>';
  const close = r'</(?:think|thinking|thnk|thik|tink|thin|hink|ink)>';
  return raw
      .replaceAll(RegExp('$open[\\s\\S]*?$close', caseSensitive: false), '') .replaceAll(RegExp('$open[\\s\\S]*\$', caseSensitive: false), '') .trim();
}
