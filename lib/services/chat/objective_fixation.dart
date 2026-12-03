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

import 'package:front_porch_ai/models/models.dart' show ChatMessage;
import 'package:front_porch_ai/services/chat/objective_mention_gate.dart';

const int kFixationRunReplies = 3;

const int kFixationRestReplies = 3;

const int kStuckStepChecks = 3;

const String kStuckChecksKey = 'stuckChecks';

int stuckChecksOf(Map<String, dynamic> task) => (task[kStuckChecksKey] as num?)?.toInt() ?? 0;

bool stepIsStuck(Map<String, dynamic> task) => stuckChecksOf(task) >= kStuckStepChecks;

bool objectiveFixated({
  required List<ChatMessage> messages,
  required Iterable<String> questTexts,
  String? speakerId,
  Set<String> ignore = const {},
}) {
  final quests = questTexts.where((q) => q.trim().isNotEmpty).toList();
  if (quests.isEmpty) return false;
  bool touches(ChatMessage m) => objectivesMentionedIn(m.promptText.toLowerCase(), quests, ignore: ignore);
  const need = kFixationRunReplies + kFixationRestReplies - 1;
  final marks = <bool>[];
  for (final m in messages.reversed) {
    if (m.isStatusBanner || m.characterId == '__director__') continue;
    if (m.isUser) {
      if (touches(m)) break;
      continue;
    }
    if (m.sender == 'System') continue;
    if (speakerId != null && m.characterId != speakerId) continue;
    marks.add(touches(m));
    if (marks.length >= need) break;
  }
  for (var end = 0; end < kFixationRestReplies; end++) {
    if (end + kFixationRunReplies > marks.length) return false;
    if (marks.sublist(end, end + kFixationRunReplies).every((t) => t)) {
      return true;
    }
  }
  return false;
}
