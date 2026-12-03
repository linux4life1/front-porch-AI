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
import 'package:front_porch_ai/services/chat/chaos_mode_service.dart';
import 'package:front_porch_ai/services/chat/group_member_realism.dart';

class ChaosInjection {
  final ChaosModeService chaosModeService;
  final CharacterCard? Function() getActiveCharacter;

  final GroupMemberRealism? Function()? getSpeakerBag;

  ChaosInjection({required this.chaosModeService, required this.getActiveCharacter, this.getSpeakerBag});

  String buildChanceTimeInjection() {
    final bag = getSpeakerBag?.call();
    final event = bag == null ? chaosModeService.pendingChaosInjection : chaosModeService.memberPending(bag);
    if (event == null || event.isEmpty) {
      return '';
    }
    final charName = getActiveCharacter()?.name ?? 'the character';
    if (bag == null) {
      chaosModeService.markEventDelivered();
    } else {
      chaosModeService.markEventDeliveredMember(bag);
    }
    return '\n[SCENE EVENT — CANON, happening this very moment:\n'
        '$event\n'
        'Open the reply with this event as it happens — do not skip it, '
        'soften it to a near-miss, or save it for later. If a detail does not '
        'fit this setting or era, swap it for the closest equivalent that '
        'does. Write $charName\'s immediate reaction in their own voice '
        'first, then let the scene continue from its consequences. Never '
        'mention "Chance Time", game mechanics, or systems.]\n';
  }
}
