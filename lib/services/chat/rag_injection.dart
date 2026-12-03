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

library;

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/memory_service.dart' show RetrievedMemory;

import 'package:front_porch_ai/services/chat/prompt_injection/story_when.dart';

import 'rag_injection/rag_cover_receipt.dart';

export 'rag_injection/rag_cover_receipt.dart';

const int kStoryDayLookbackCap = 200;

int? storyDayAt(List<ChatMessage> messages, int positionStart, int positionEnd, {int basePosition = 0}) {
  if (messages.isEmpty) return null;

  int? dayOf(int i) {
    final meta = messages[i].activeMetadata;
    final state = meta?['realism_state'];
    if (state is Map) {
      final d = (state['dayCount'] as num?)?.toInt();
      if (d != null) return d;
    }
    final top = meta?['story_day'] ?? meta?['storyDay'] ?? meta?['dayCount'];
    if (top is num) return top.toInt();
    return null;
  }

  if (positionStart < basePosition) return null;
  final start = (positionStart - basePosition).clamp(0, messages.length - 1);
  final end = (positionEnd - basePosition).clamp(0, messages.length - 1);
  if (start > end) return null;
  for (var i = start; i <= end; i++) {
    final d = dayOf(i);
    if (d != null) return d;
  }
  final floor = (start - kStoryDayLookbackCap).clamp(0, start);
  for (var i = start - 1; i >= floor; i--) {
    final d = dayOf(i);
    if (d != null) return d;
  }
  return null;
}

List<RetrievedMemory> chronologicalRagOrder(List<RetrievedMemory> memories, String currentSessionId) {
  final others = <RetrievedMemory>[];
  final own = <RetrievedMemory>[];
  for (final m in memories) {
    (m.sessionId == currentSessionId ? own : others).add(m);
  }
  own.sort((a, b) => a.positionStart.compareTo(b.positionStart));
  return [...others, ...own];
}

String formatRagLine(String content, {int? day, required bool otherChat, int? today}) {
  final ago = today == null || day == null || today <= day ? '' : ' — ${storyDaysAgo(today - day)}';
  final stamp = otherChat
      ? '(another chat) '
      : day != null
      ? '(Day $day$ago) '
      : '';
  return '- $stamp$content';
}

String composeRagQuery({String emotion = '', String fixation = '', String hotJournalLine = '', String lastWords = ''}) {
  final parts = <String>[];
  final e = emotion.trim();
  if (e.isNotEmpty) parts.add('feeling $e');
  final f = fixation.trim();
  if (f.isNotEmpty) parts.add('on the mind: $f');
  final h = hotJournalLine.trim();
  if (h.isNotEmpty) parts.add('remembered: $h');
  final w = lastWords.trim();
  if (w.isNotEmpty) parts.add(w);
  return parts.join('\n');
}

String lastWordsFromMessages(List<ChatMessage> messages) {
  if (messages.isEmpty) return '';
  final last = messages.last;
  final parts = <String>['${last.sender}: ${last.promptText}'];
  final floor = (messages.length - 4).clamp(0, messages.length);
  for (var i = messages.length - 1; i >= floor; i--) {
    final m = messages[i];
    if (identical(m, last)) continue;
    final t = m.promptText;
    if (t.contains('[shared a photo:')) {
      parts.add('${m.sender}: $t');
    }
  }
  return parts.join('\n');
}

String lastSpokenLineFromMessages(List<ChatMessage> messages) {
  if (messages.isEmpty) return '';
  final last = messages.last;
  return '${last.sender}: ${last.promptText}';
}

bool isReachingForQuote(String lastWords) {
  final t = lastWords.toLowerCase();
  if (t.trim().isEmpty) return false;
  if (RegExp(r'\bwhat did (you|i|we|they|she|he) (say|tell|promise)\b').hasMatch(t)) {
    return true;
  }
  if (RegExp(r'\b(exact(ly)? words|word for word)\b').hasMatch(t)) {
    return true;
  }
  if (RegExp(r'\b(what you said|what i said|what you promised|what i promised)\b').hasMatch(t)) {
    return true;
  }
  if (RegExp(r'\b((can you )?quote|quoted)\b').hasMatch(t)) {
    return true;
  }
  if (RegExp(r'\bvows\b').hasMatch(t) && t.contains('?')) {
    return true;
  }
  if (RegExp(r'\bremember what (you|i|we|they|she|he) (said|told|promised)\b').hasMatch(t)) {
    return true;
  }
  if (RegExp(r'\bremember (where|how|who)\b').hasMatch(t)) {
    return true;
  }
  if (RegExp(r'\bremember (our|my|your)\b').hasMatch(t) && t.contains('?')) {
    return true;
  }
  return false;
}

List<RetrievedMemory> capRagWindows(List<RetrievedMemory> uncovered, {required bool reachingForQuote}) {
  if (uncovered.isEmpty || reachingForQuote) return uncovered;
  return [uncovered.first];
}

const String kRagRememberedHeader =
    '[Remembered from earlier (already happened — not happening now, '
    'do not replay as the scene):\n';

const String kRagQuoteHeader =
    '[Words they are reaching for, from earlier (already happened — '
    'quote only if asked):\n';

bool ragHasCues({String emotion = '', String fixation = '', String hotJournalLine = ''}) =>
    emotion.trim().isNotEmpty || fixation.trim().isNotEmpty || hotJournalLine.trim().isNotEmpty;

bool shouldRetrieveRag({required bool hasCues, required bool reachingForQuote}) => hasCues || reachingForQuote;

String rememberedLineFromWindow(String content) {
  final lines = [
    for (final raw in content.split('\n'))
      if (raw.trim().isNotEmpty) raw.trim(),
  ];
  if (lines.isEmpty) return content.trim();
  String body(String line) {
    final m = RegExp(r'^[^:\n]{1,40}:\s*(.*)').firstMatch(line);
    return (m != null ? m.group(1)! : line).trim();
  }

  if (lines.length == 1) {
    final one = body(lines.first);
    return one.isEmpty ? lines.first : one;
  }
  final bodies = [for (final l in lines) body(l)].where((b) => b.isNotEmpty);
  if (bodies.isEmpty) return lines.first;
  return bodies.reduce((a, b) => coverContentTokens(b).length > coverContentTokens(a).length ? b : a);
}

String rememberedAttributedLine(String content) {
  final lines = [
    for (final raw in content.split('\n'))
      if (raw.trim().isNotEmpty) raw.trim(),
  ];
  if (lines.isEmpty) return content.trim();
  final chosenBody = rememberedLineFromWindow(content);
  final prefix = RegExp(r'^([^:\n]{1,40}):\s*(.*)');
  for (final line in lines) {
    final m = prefix.firstMatch(line);
    if (m == null) continue;
    final speaker = m.group(1)!.trim();
    final body = m.group(2)!.trim();
    if (body != chosenBody) continue;
    if (speaker.isEmpty) return chosenBody;
    return '$speaker: $chosenBody';
  }
  return chosenBody;
}

String buildRagMemoriesBlock({
  required List<RetrievedMemory> memories,
  required String currentSessionId,
  required Map<RetrievedMemory, int?> days,
  required bool reachingForQuote,
  int? today,
}) {
  if (memories.isEmpty) return '';
  String lineFor(RetrievedMemory m) => formatRagLine(
    reachingForQuote ? m.content : rememberedAttributedLine(m.content),
    day: days[m],
    otherChat: m.sessionId != currentSessionId,
    today: today,
  );
  final header = reachingForQuote ? kRagQuoteHeader : kRagRememberedHeader;
  return '\n$header'
      '${chronologicalRagOrder(memories, currentSessionId).map(lineFor).join('\n')}]\n';
}
