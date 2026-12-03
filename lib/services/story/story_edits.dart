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

import 'dart:math';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/story/story_xml.dart';

class EditReport {
  final String text;

  final List<ProseEdit> applied;

  final List<({ProseEdit edit, String reason})> failed;

  const EditReport({required this.text, this.applied = const [], this.failed = const []});

  bool get changed => applied.isNotEmpty;
}

abstract final class StoryEdits {
  static const maxChangeRatio = 0.6;

  static List<ProseEdit> parse(String raw) {
    final text = StoryXml.clean(raw);
    var blocks = StoryXml.all(text, 'edit');
    if (blocks.isEmpty) blocks = StoryXml.all(text, 'search_replace');
    if (blocks.isEmpty && StoryXml.has(text, 'find')) blocks = [text];
    final edits = <ProseEdit>[];
    for (final block in blocks) {
      final find = _field(block, const ['find', 'search', 'original']);
      if (find == null || find.trim().isEmpty) continue;
      final replace = _field(block, const ['replace', 'rewritten', 'replacement']) ?? '';
      edits.add(ProseEdit(find: find, replace: replace));
    }
    return edits;
  }

  static String? _field(String block, List<String> names) {
    for (final n in names) {
      final inner = StoryXml.all(block, n, limit: 1);
      if (inner.isNotEmpty) return StoryXml.decode(inner.first);
    }
    return null;
  }

  static EditReport apply(String original, List<ProseEdit> edits) {
    var text = original;
    final applied = <ProseEdit>[];
    final failed = <({ProseEdit edit, String reason})>[];
    for (final edit in edits) {
      final at = locate(text, edit.find);
      if (at == null) {
        failed.add((edit: edit, reason: 'passage not found'));
        continue;
      }
      final before = text.substring(at.start, at.end);
      final after = text.contains(edit.find) ? edit.replace : edit.replace.trim();
      if (before == after) {
        failed.add((edit: edit, reason: 'edit makes no change'));
        continue;
      }
      text = text.substring(0, at.start) + after + text.substring(at.end);
      applied.add(ProseEdit(find: before, replace: after));
    }
    return EditReport(text: text, applied: applied, failed: failed);
  }

  static ({int start, int end})? locate(String haystack, String needle) {
    if (needle.trim().isEmpty) return null;
    var start = haystack.indexOf(needle);
    if (start != -1) return (start: start, end: start + needle.length);
    final trimmed = needle.trim();
    start = haystack.indexOf(trimmed);
    if (start != -1) return (start: start, end: start + trimmed.length);

    final flatHay = _flatten(haystack);
    final flatNeedle = _flatten(trimmed);
    start = flatHay.indexOf(flatNeedle);
    if (start != -1) return (start: start, end: start + flatNeedle.length);

    final flexible = RegExp(flatNeedle.split(RegExp(r'\s+')).map(RegExp.escape).join(r'\s+')).firstMatch(flatHay);
    if (flexible != null) return (start: flexible.start, end: flexible.end);

    if (flatNeedle.length >= 80) {
      final head = flatNeedle.substring(0, 40);
      final tail = flatNeedle.substring(flatNeedle.length - 40);
      final headAt = flatHay.indexOf(head);
      if (headAt != -1 && flatHay.indexOf(head, headAt + 1) == -1) {
        final tailAt = flatHay.indexOf(tail, headAt + head.length);
        if (tailAt != -1 &&
            flatHay.indexOf(tail, tailAt + 1) == -1 &&
            tailAt + tail.length - headAt <= 3 * flatNeedle.length) {
          return (start: headAt, end: tailAt + tail.length);
        }
      }
    }
    return null;
  }

  static String _flatten(String text) => text
      .replaceAll(RegExp('[‘’‚‛]'), "'")
      .replaceAll(RegExp('[“”„‟]'), '"')
      .replaceAll(RegExp('[–—]'), '-')
      .replaceAll('…', '.')
      .replaceAll(RegExp('[   ]'), ' ');

  static double changeRatio(String before, String after) {
    final oldWords = before.split(RegExp(r'\s+'))..removeWhere((w) => w.isEmpty);
    final newWords = after.split(RegExp(r'\s+'))..removeWhere((w) => w.isEmpty);
    final afterChars = newWords.fold<int>(0, (n, w) => n + w.length);
    if (afterChars == 0) return 0;
    var prev = List<int>.filled(newWords.length + 1, 0);
    var curr = List<int>.filled(newWords.length + 1, 0);
    for (var i = 1; i <= oldWords.length; i++) {
      for (var j = 1; j <= newWords.length; j++) {
        curr[j] = oldWords[i - 1] == newWords[j - 1] ? prev[j - 1] + newWords[j - 1].length : max(prev[j], curr[j - 1]);
      }
      final swap = prev;
      prev = curr;
      curr = swap;
    }
    return (afterChars - prev[newWords.length]) / afterChars;
  }
}
