// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chargen/chargen.dart';
import 'package:front_porch_ai/utils/utils.dart';

String cleanGeneratedGreeting(String raw) {
  String cleaned = raw.trim();

  if (cleaned.startsWith('"') && cleaned.endsWith('"')) {
    cleaned = cleaned.substring(1, cleaned.length - 1);
  }

  cleaned = cleaned
      .replaceAll(RegExp(r'^(First message|Opening message|Greeting):?\s*', caseSensitive: false), '')
      .trim();

  return fixDynamicMacroBraces(cleaned);
}

String stripGenContent(String raw) {
  return JsonSanitizer.sanitize(raw);
}

CharacterCard? parseGeneratedCardJson(String jsonStr, String fallbackName) {
  try {
    final data = json.decode(jsonStr) as Map<String, dynamic>;
    debugPrint('CharacterGen: Direct JSON parse succeeded');
    return _buildCard(data, fallbackName);
  } catch (e) {
    debugPrint('CharacterGen: Direct parse failed: $e');
  }

  try {
    String fixed = JsonSanitizer.escapeControlCharsInStrings(jsonStr);
    fixed = fixed.replaceAll(RegExp(r',\s*}'), '}').replaceAll(RegExp(r',\s*]'), ']');
    final data = json.decode(fixed) as Map<String, dynamic>;
    debugPrint('CharacterGen: Newline-fixed parse succeeded');
    return _buildCard(data, fallbackName);
  } catch (e) {
    debugPrint('CharacterGen: Newline-fixed parse failed: $e');
  }

  try {
    final data = regexExtractCardFields(jsonStr);
    if (data.isNotEmpty) {
      debugPrint('CharacterGen: Regex extraction succeeded (${data.length} keys)');
      return _buildCard(data, fallbackName);
    }
  } catch (e) {
    debugPrint('CharacterGen: Regex extraction failed: $e');
  }

  debugPrint('CharacterGen: All parse strategies failed');
  return null;
}

Map<String, dynamic> regexExtractCardFields(String raw) {
  final result = <String, dynamic>{};
  final knownKeys = [
    'description',
    'personality',
    'scenario',
    'first_message',
    'alternate_greetings',
    'example_dialogue',
    'system_prompt',
    'tags',
    'image_prompt',
    'lorebook',
  ];

  for (int i = 0; i < knownKeys.length; i++) {
    final key = knownKeys[i];
    final keyPattern = RegExp('"$key"\\s*:\\s*');
    final keyMatch = keyPattern.firstMatch(raw);
    if (keyMatch == null) continue;

    final valueStart = keyMatch.end;

    final firstChar = raw.substring(valueStart).trimLeft();
    if (firstChar.startsWith('[')) {
      final arrStart = raw.indexOf('[', valueStart);
      final arrEnd = _findMatchingBracket(raw, arrStart, '[', ']');
      if (arrEnd > arrStart) {
        final arrStr = raw.substring(arrStart, arrEnd + 1);
        try {
          final fixed = JsonSanitizer.escapeControlCharsInStrings(arrStr).replaceAll(RegExp(r',\s*]'), ']');
          result[key] = json.decode(fixed);
        } catch (_) {
          result[key] = _extractArrayStrings(arrStr);
        }
      }
    } else if (firstChar.startsWith('"')) {
      final strStart = raw.indexOf('"', valueStart);
      String? value = _extractStringValue(raw, strStart, knownKeys, i);
      if (value != null) {
        result[key] = value;
      }
    }
  }

  return result;
}

String? _extractStringValue(String raw, int start, List<String> keys, int currentIdx) {
  if (start < 0 || start >= raw.length) return null;

  final contentStart = start + 1;

  int? nextBoundary;
  for (int j = 0; j < keys.length; j++) {
    if (j == currentIdx) continue;
    final nextKeyPattern = RegExp('"${keys[j]}"\\s*:');
    final nextMatch = nextKeyPattern.firstMatch(raw.substring(contentStart));
    if (nextMatch == null) continue;
    final at = contentStart + nextMatch.start;
    if (nextBoundary == null || at < nextBoundary) nextBoundary = at;
  }

  nextBoundary ??= raw.lastIndexOf('}');
  if (nextBoundary <= contentStart) return null;

  var value = raw.substring(contentStart, nextBoundary);

  value = value.replaceAll(RegExp(r'[\s,]*"?\s*,?\s*$'), '');
  if (value.endsWith('"')) value = value.substring(0, value.length - 1);

  value = value.replaceAll('\\n', '\n').replaceAll('\\t', '\t').replaceAll('\\"', '"').replaceAll('\\\\', '\\');

  return value.trim();
}

List<String> _extractArrayStrings(String arrStr) {
  final results = <String>[];
  var inner = arrStr.trim();
  if (inner.startsWith('[')) inner = inner.substring(1);
  if (inner.endsWith(']')) inner = inner.substring(0, inner.length - 1);

  final parts = inner.split(RegExp(r'"\s*,\s*"'));
  for (var part in parts) {
    part = part.trim();
    if (part.startsWith('"')) part = part.substring(1);
    if (part.endsWith('"')) part = part.substring(0, part.length - 1);
    if (part.isNotEmpty) results.add(part);
  }
  return results;
}

int _findMatchingBracket(String s, int start, String open, String close) {
  int depth = 0;
  bool inStr = false;
  for (int i = start; i < s.length; i++) {
    final ch = s[i];
    if (ch == '"' && (i == 0 || s[i - 1] != '\\')) {
      inStr = !inStr;
    } else if (!inStr) {
      if (ch == open) depth++;
      if (ch == close) {
        depth--;
        if (depth == 0) return i;
      }
    }
  }
  return -1;
}

CharacterCard _buildCard(Map<String, dynamic> data, String fallbackName) {
  final card = CharacterCard(
    name: fallbackName,
    description: _getString(data, 'description'),
    personality: _getString(data, 'personality'),
    scenario: _getString(data, 'scenario'),
    firstMessage: _getString(data, 'first_message'),
    mesExample: _getString(data, 'example_dialogue'),
    systemPrompt: _getString(data, 'system_prompt'),
    alternateGreetings: _getStringList(data, 'alternate_greetings'),
    tags: _getStringList(data, 'tags'),
  );

  final lorebookData = data['lorebook'];
  if (lorebookData is List && lorebookData.isNotEmpty) {
    final generated = <GeneratedLoreEntry>[];
    for (final entry in lorebookData) {
      if (entry is Map<String, dynamic>) {
        generated.add(
          GeneratedLoreEntry(
            name: entry['name']?.toString() ?? '',
            key: entry['key']?.toString() ?? '',
            content: entry['content']?.toString() ?? '',
            category: entry['category']?.toString() ?? '',
            secondary: entry['secondary']?.toString() ?? '',
          ),
        );
      }
    }
    final lorebook = buildSmartLorebook(generated);
    if (lorebook != null) {
      card.lorebook = lorebook;
      debugPrint('CharacterGen: Parsed ${lorebook.entries.length} lorebook entries');
    }
  }

  return card;
}

String _getString(Map<String, dynamic> data, String key) {
  final val = data[key];
  if (val is String) return val;
  if (val != null) return val.toString();
  return '';
}

List<String> _getStringList(Map<String, dynamic> data, String key) {
  final val = data[key];
  if (val is List) {
    return val.map((e) => e.toString().replaceAll(RegExp(r'[\n\r]+'), ' ').trim()).where((s) => s.isNotEmpty).toList();
  }
  return [];
}
