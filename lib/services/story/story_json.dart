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
import 'package:front_porch_ai/utils/reasoning_markers.dart';

abstract final class StoryJson {
  static String stripThinkTags(String text) {
    var result = canonicalizeReasoning(text).replaceAll(RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false), '');
    result = result.replaceAll(RegExp(r'<reasoning>[\s\S]*?</reasoning>', caseSensitive: false), '');
    final openTagIdx = result.indexOf(RegExp(r'<think>', caseSensitive: false));
    if (openTagIdx != -1) {
      final jsonStart = result.indexOf('{', openTagIdx);
      if (jsonStart != -1) {
        result = result.substring(jsonStart);
      } else {
        result = result.substring(0, openTagIdx);
      }
    }
    return result.trim();
  }

  static String cleanJson(String text) {
    if (text.isEmpty) return '';

    var cleaned = stripThinkTags(text);
    debugPrint('[StoryPipeline] After stripping think tags: ${cleaned.length} chars (was ${text.length})');

    final codeBlockMatch = RegExp(r'```(?:json)?\s*([\s\S]*?)\s*```').firstMatch(cleaned);
    if (codeBlockMatch != null) return codeBlockMatch.group(1)!.trim();

    final start = cleaned.indexOf('{');
    final end = cleaned.lastIndexOf('}');
    if (start != -1 && end != -1 && end > start) {
      return cleaned.substring(start, end + 1);
    }

    return cleaned.trim();
  }

  static String _repairTruncatedJson(String json) {
    var openBraces = 0;
    var openBrackets = 0;
    var inString = false;
    var escaped = false;

    for (int i = 0; i < json.length; i++) {
      final c = json[i];
      if (escaped) {
        escaped = false;
        continue;
      }
      if (c == '\\') {
        escaped = true;
        continue;
      }
      if (c == '"') {
        inString = !inString;
        continue;
      }
      if (inString) continue;
      if (c == '{') openBraces++;
      if (c == '}') openBraces--;
      if (c == '[') openBrackets++;
      if (c == ']') openBrackets--;
    }

    var repaired = json;
    if (inString) repaired += '"';

    for (int i = 0; i < openBrackets; i++) {
      repaired += ']';
    }
    for (int i = 0; i < openBraces; i++) {
      repaired += '}';
    }

    return repaired;
  }

  static Map<String, dynamic>? parseJson(String raw) {
    final cleaned = cleanJson(raw);
    if (cleaned.isEmpty) return null;

    try {
      return jsonDecode(cleaned) as Map<String, dynamic>;
    } catch (_) { /* no-op */ }

    try {
      final repaired = _repairTruncatedJson(cleaned);
      debugPrint('[StoryPipeline] Attempting repaired JSON parse...');
      return jsonDecode(repaired) as Map<String, dynamic>;
    } catch (e) {
      debugPrint('[StoryPipeline] JSON parse error: $e');
      debugPrint(
        '[StoryPipeline] Cleaned text (first 500): ${cleaned.length > 500 ? cleaned.substring(0, 500) : cleaned}',
      );
      return null;
    }
  }
}
