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

import 'package:front_porch_ai/database/database.dart' show JournalMemoryData;
import 'package:front_porch_ai/services/chat/milestone_feed.dart';

abstract final class JournalReadingOrder {
  static List<JournalMemoryData> cards(Iterable<JournalMemoryData> stored) {
    final list = stored.toList();
    return [...list.where((c) => c.pinned).toList().reversed, ...list.where((c) => !c.pinned).toList().reversed];
  }

  static List<MilestoneEntry> timeline(Iterable<MilestoneEntry> chronological) {
    final list = chronological.toList();
    int? day = list.map((e) => e.storyDay).nonNulls.firstOrNull;
    final dated = <MilestoneEntry>[];
    for (final e in list) {
      day = e.storyDay ?? day;
      dated.add(e.storyDay == day ? e : _onDay(e, day));
    }
    return dated.reversed.toList();
  }

  static MilestoneEntry _onDay(MilestoneEntry e, int? day) => MilestoneEntry(
    kind: e.kind,
    text: e.text,
    storyDay: day,
    position: e.position,
    emotion: e.emotion,
    wallTime: e.wallTime,
  );
}
