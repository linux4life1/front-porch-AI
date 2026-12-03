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

import 'package:front_porch_ai/database/database.dart' show Objective;

const String kObjectiveOriginUser = 'user';

const String kObjectiveOriginCard = 'card';

const String kObjectiveOriginCharacter = 'character';

const String kObjectiveOriginPlanner = 'planner';

const String kObjectiveStatusDormant = 'dormant';

const String kObjectiveStatusDone = 'done';

const String kObjectiveStatusOvertaken = 'overtaken';

enum ObjectiveEnd { achieved, letGo }

String objectiveOrigin(Objective o) {
  final stored = o.origin?.trim() ?? '';
  if (stored.isNotEmpty) return stored;
  return (o.servedAmbition?.trim().isNotEmpty ?? false) ? kObjectiveOriginCharacter : kObjectiveOriginUser;
}

bool objectiveIsOwnWant(Objective o) {
  final origin = objectiveOrigin(o);
  return origin == kObjectiveOriginCharacter || origin == kObjectiveOriginPlanner;
}

bool objectiveStepsAreAuthored(Objective o) {
  final origin = objectiveOrigin(o);
  return origin == kObjectiveOriginUser || origin == kObjectiveOriginCard;
}

bool objectiveIsDormant(Objective o) => o.status == kObjectiveStatusDormant;

List<String> recentEndedObjectiveLines(Iterable<Objective> rows, {int take = 3}) {
  final ended = [
    for (final o in rows)
      if (!o.active &&
          o.origin != kObjectiveOriginPlanner &&
          (o.status == kObjectiveStatusDone || o.status == kObjectiveStatusOvertaken))
        o,
  ]..sort((a, b) => (b.endedAt ?? b.createdAt).compareTo(a.endedAt ?? a.createdAt));
  return [
    for (final o in ended.take(take))
      o.status == kObjectiveStatusDone ? 'finished: ${o.objective.trim()}' : 'let go: ${o.objective.trim()}',
  ];
}
