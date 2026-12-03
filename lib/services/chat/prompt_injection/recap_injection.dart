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
import 'package:front_porch_ai/services/chat/clock_resolve.dart';
import 'package:front_porch_ai/services/chat/story_clock.dart';

import 'story_when.dart';

bool recapIsRedundant({required int dropped, required int basePosition}) => dropped == 0 && basePosition == 0;

({String? text, int? cursor}) recapColumnsForSave({
  required bool boundToThisSession,
  required bool clearArmed,
  required String memory,
  required int memoryCursor,
  String? stored,
  int? storedCursor,
}) {
  final trimmed = memory.trim();
  final writeMemory = boundToThisSession && (trimmed.isNotEmpty || clearArmed);
  if (!writeMemory) {
    return (text: stored, cursor: storedCursor);
  }
  return (text: trimmed.isEmpty ? null : memory, cursor: memoryCursor > 0 ? memoryCursor : null);
}

String recapBlockForTurn({required String recap, required bool journalEnabled, required bool isGuest, String? asOf}) {
  if (!journalEnabled || isGuest) return '';
  return buildRecapBlock(recap: recap, asOf: asOf);
}

String buildRecapBlock({required String recap, String? asOf}) {
  if (recap.isEmpty) return '';
  final when = asOf == null || asOf.isEmpty ? '' : ', as of $asOf';
  return '\n[Earlier in this story (a recap for memory$when; not new prose — '
      'do not continue or restate it): $recap]\n';
}

String? recapAsOf({
  required List<ChatMessage> messages,
  required int cursor,
  required DateTime startDate,
  required int currentDay,
}) {
  for (var i = cursor.clamp(0, messages.length) - 1; i >= 0; i--) {
    final m = messages[i];
    if (m.isUser) continue;
    final at = slotClockAfter(m.activeMetadata);
    if (at == null) continue;
    final day = StoryClock.dayCountFor(at, startDate);
    return '${storyDayLabel(day, startDate, clock: at)} — '
        '${storyDaysAgo(currentDay - day)}';
  }
  return null;
}
