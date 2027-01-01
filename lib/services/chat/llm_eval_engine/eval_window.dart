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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/utils/reasoning_markers.dart';

List<ChatMessage> messagesThroughLastUser(List<ChatMessage> msgs) {
  final i = msgs.lastIndexWhere((m) => m.isUser);
  return i < 0 || i == msgs.length - 1 ? msgs : msgs.sublist(0, i + 1);
}

// A prefetched dream can sit just before the latest user message. It
// wasn't spoken and must not displace a waking turn in any judge's window.
Iterable<ChatMessage> _recentTurns(List<ChatMessage> msgs, int count) =>
    msgs.reversed.where((m) => !m.isDream).take(count).where((m) => !m.isPrivateCutaway).toList().reversed;

String _format(Iterable<ChatMessage> turns) =>
    turns.map((m) => '${m.sender}: ${clampEvalMessage(m.promptText)}').join('\n');

String recentExchangeThroughLastUser(List<ChatMessage> msgs, {int take = 3, bool group = false}) {
  if (take < 1) return '';
  final throughUser = messagesThroughLastUser(msgs);
  if (!group || throughUser.isEmpty || !throughUser.last.isUser) {
    return recentExchange(throughUser, take: take);
  }
  final turns = throughUser.reversed.where((m) => !m.isDream).take(take + 1).toList().reversed;
  if (turns.isEmpty) return '';
  final window = turns.skip(turns.length > take ? 1 : 0).where((m) => !m.isPrivateCutaway);
  final history = window.take(window.length - 1);
  if (!history.any((m) => m.isUser)) return _format(window);
  // Preserve the speaker-visible window. Separate the decision being
  // scored from earlier proposals and the other participants' reactions.
  return [
    _format(history),
    '[Latest user turn to score. Earlier lines are context. Respect changes of plan. '
    'Do not attribute another speaker’s choices to the user.]',
    if (turns.length > take)
      '[Give one assessment for the current character only. Keep each reason to a short phrase.]',
    _format([turns.last]),
  ].join('\n');
}

String recentExchange(List<ChatMessage> msgs, {int take = 3}) {
  return _format(_recentTurns(msgs, take));
}

const int kEvalMessageCharCap = 4000;

const String kEvalClampMarker = '[… middle of a very long message omitted for this evaluation …]';

String clampEvalMessage(String text) {
  if (text.length <= kEvalMessageCharCap) return text;
  final head = (kEvalMessageCharCap * 2) ~/ 3;
  final tail = kEvalMessageCharCap - head;
  return '${text.substring(0, head)}\n$kEvalClampMarker\n'
      '${text.substring(text.length - tail)}';
}

String stripEvalThinkBlocks(String text) {
  String cleaned = canonicalizeReasoning(text).replaceAll(RegExp(r'<think>.*?</think>', dotAll: true), '').trim();
  final unclosed = cleaned.indexOf('<think>');
  if (unclosed >= 0) {
    cleaned = cleaned.substring(0, unclosed).trim();
  }
  final orphan = cleaned.lastIndexOf('</think>');
  if (orphan >= 0) {
    final after = cleaned.substring(orphan + '</think>'.length).trim();
    if (after.isNotEmpty) cleaned = after;
  }
  return cleaned;
}
