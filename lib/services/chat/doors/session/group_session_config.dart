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

import 'package:front_porch_ai/models/group_chat.dart';

class GroupSessionConfig {
  Map<String, String> authorNotes = {};
  Map<String, int> authorNoteStrengths = {};

  Map<String, String> characterSystemPrompts = {};

  bool ragEnabled = true;
  int retrievalCount = 4;
  double memoryBudgetPercent = 10.0;
  Map<String, double> characterRAGPriorities = {};

  void seedNewChatDefaults(GroupChat group) {
    characterSystemPrompts = Map.of(group.characterSystemPrompts);
    final live = [
      for (final e in group.characterAuthorNotes.entries)
        if (e.value.enabled) e,
    ];
    authorNotes = {for (final e in live) e.key: e.value.note};
    authorNoteStrengths = {for (final e in live) e.key: e.value.strength};
  }
}
