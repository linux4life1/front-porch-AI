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

import 'package:front_porch_ai/services/chat/presence_derive.dart';
import 'package:front_porch_ai/services/chat/relationship_service.dart';

class BehavioralInjection {
  final RelationshipService relationshipService;
  final bool Function() getRealismEnabled;
  final String Function()? getOccupation;
  final String Function()? getHours;
  final String Function()? getOccupationBrief;
  final List<int>? Function()? getWorkDays;
  final int Function()? getClockMinutes;
  final int Function()? getWeekday;
  final bool Function()? getIsGroup;
  final bool Function()? getHeldAway;
  final bool Function()? lastTurnWasPrivate;

  BehavioralInjection({
    required this.relationshipService,
    required this.getRealismEnabled,
    this.getOccupation,
    this.getHours,
    this.getOccupationBrief,
    this.getWorkDays,
    this.getClockMinutes,
    this.getWeekday,
    this.getIsGroup,
    this.getHeldAway,
    this.lastTurnWasPrivate,
  });

  String buildFixationInjection() {
    if (!getRealismEnabled()) return '';
    if (relationshipService.activeFixation.isEmpty || relationshipService.fixationLifespan <= 0) {
      return '';
    }
    return 'On the mind lately: "${relationshipService.activeFixation}" — a '
        'background thought that colors mood and reactions; it never '
        'overrides the scene, surfacing openly only if conversation '
        'naturally touches it.';
  }

  String buildPositionInjection() {
    if (!getRealismEnabled()) return '';
    final stance = relationshipService.spatialStance.trim();
    final group = getIsGroup?.call() ?? false;
    final occ = getOccupation?.call() ?? '';
    final hours = getHours?.call() ?? '';
    final brief = getOccupationBrief?.call() ?? '';
    final held = getHeldAway?.call() ?? false;
    final where = derivePresence(
      occupation: occ,
      hours: hours,
      clockMinutes: getClockMinutes?.call() ?? 0,
      weekday: getWeekday?.call() ?? DateTime.tuesday,
      workDays: getWorkDays?.call(),
      heldAway: held,
      inScene: inSceneForPresence(stance: stance, withUser: relationshipService.withUser),
    );
    if (where == PresenceWhere.atWork) {
      return atWorkPromptLine(occupation: occ, occupationBrief: brief);
    }
    if (where == PresenceWhere.away && (!group || held)) {
      final here = stance.isEmpty ? '' : ' ($stance)';
      return 'Away from {{user}}$here. Write from there.';
    }
    final identity = where == PresenceWhere.withYou
        ? offShiftWorkIdentityLine(
            occupation: occ,
            occupationBrief: brief,
            hours: hours,
            weekday: getWeekday?.call() ?? DateTime.tuesday,
            workDays: getWorkDays?.call(),
            clockMinutes: getClockMinutes?.call() ?? 0,
          )
        : '';
    // A private turn leaves the shared posture untouched. On re-entry it
    // predates the actor's own scene, so let the next reply establish it.
    if (stance.isEmpty || (group && lastTurnWasPrivate?.call() == true)) return identity;
    final position =
        'Position: $stance — ground actions in '
        'this, but moving and changing position is fine as the scene demands.';
    if (identity.isEmpty) return position;
    return '$identity\n$position';
  }

  String buildBehavioralMechanicsInjection() => [buildFixationInjection(), buildPositionInjection()].where((l) => l.isNotEmpty).join('\n');
}
