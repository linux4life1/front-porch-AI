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

import 'dart:io';

import 'package:front_porch_ai/utils/utils.dart';

final _action = RegExp(r'\*[^*]+\*', dotAll: true);
final _oocParen = RegExp(r'\(OOC:.*?\)', caseSensitive: false);
final _oocBracket = RegExp(r'\[OOC:.*?\]', caseSensitive: false);
final _link = RegExp(r'\[([^\]]+)\]\([^\)]+\)');

/// An engine only sees one voice segment at a time. Keep every expression
/// that needs both delimiters intact for the normal speech filters.
Iterable<RegExpMatch> ttsProtectedSpans(String text, {required bool ignoreAsterisks}) sync* {
  if (ignoreAsterisks) yield* _action.allMatches(text);
  yield* _oocParen.allMatches(text);
  yield* _oocBracket.allMatches(text);
  if (text.contains('](')) yield* _link.allMatches(text);
}

String sanitizeTtsText(
  String text, {
  required bool replaceCurlyQuotes,
  required bool ignoreAsterisks,
  required bool narrateQuotedOnly,
  bool linksResolved = false,
}) {
  var result = stripThinkTags(text);

  if (replaceCurlyQuotes) {
    result = result.replaceAll('“', '"').replaceAll('”', '"').replaceAll('‘', "'").replaceAll('’', "'");
  }

  if (ignoreAsterisks) {
    result = result.replaceAll(_action, ' ');
  }
  // Exclude notes before extracting quotes, including quoted stage directions.
  result = result.replaceAll(_oocParen, '').replaceAll(_oocBracket, '');
  if (narrateQuotedOnly) {
    final quotePattern = RegExp(r'["“]([^"”]+)["”]', dotAll: true);
    final matches = quotePattern.allMatches(result);
    final extracted = matches.map((m) => m.group(1)?.trim() ?? '').where((s) => s.isNotEmpty).toList();

    result = extracted.isNotEmpty ? extracted.join('. ') : '';
  }

  result = result.replaceAll(RegExp(r'\*'), '');
  result = result.replaceAll(RegExp(r'#{1,6}\s'), '');
  result = result.replaceAll(RegExp(r'[_~`]'), '');
  // Expressive playback resolved links before splitting the text into
  // utterances. A second pass here would delete ordinary parentheticals.
  if (!linksResolved) {
    result = result.replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^\)]+\)'), (m) => m[1]!);
    result = result.replaceAll(RegExp(r'!\[.*?\]\(.*?\)'), '');
  }
  result = result.replaceAll(RegExp(r':[a-zA-Z0-9_]+:'), '');
  result = result.replaceAll(
    RegExp(
      r'[\u{1F600}-\u{1F64F}\u{1F300}-\u{1F5FF}\u{1F680}-\u{1F6FF}\u{2600}-\u{26FF}\u{2700}-\u{27BF}\u{1F900}-\u{1F9FF}\u{1FA00}-\u{1FA6F}]',
      unicode: true,
    ),
    '',
  );
  result = result.replaceAll(RegExp(r'\s+'), ' ');

  return result.trim();
}

List<String> splitTtsSentences(String text) {
  final sentences = <String>[];
  final parts = text.split(RegExp(r'(?<=[.!?])\s+'));
  for (final part in parts) {
    if (part.trim().isEmpty) continue;
    if (sentences.isNotEmpty && sentences.last.length < 20) {
      sentences.last = '${sentences.last} ${part.trim()}';
    } else {
      sentences.add(part.trim());
    }
  }
  if (sentences.isEmpty && text.trim().isNotEmpty) {
    sentences.add(text.trim());
  }
  return sentences;
}

void cleanupTtsFiles(List<File> files) {
  for (final file in files) {
    try {
      file.deleteSync();
    } catch (_) {
      /* no-op */
    }
  }
}
