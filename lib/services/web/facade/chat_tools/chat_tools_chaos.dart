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
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/utils/character_id.dart';

Map<String, dynamic> chaosBlock(
  ChatService chat,
  ChaosModeService chaos, {
  CharacterCard? switchOwner,
  String? switchId,
}) {
  final group = switchOwner != null && switchId != null;
  return {
    'enabled': group ? chat.chaosSwitchFor(switchId) : chaos.chaosModeEnabled,
    'nsfwEnabled': group ? chat.chaosNsfwFor(switchId) : chaos.chaosNsfwEnabled,
    'pressure': group ? chat.chaosPressureFor(switchId) : chaos.chaosPressure,
    'hasPendingEvent': group ? chat.chaosHasPendingFor(switchId) : chaos.hasPendingChaosEvent,
    'adultAllowed': chaos.adultAllowed,
    'base': chaos.frequency.base,
    'growth': chaos.frequency.growth,
    'cooldownTurns': group ? chat.chaosCooldownFor(switchId) : chaos.cooldownTurns,
    'memberId': group ? groupMemberStoreId(switchOwner) : null,
    'cast': [
      for (final c in chat.groupCharacters)
        if (!c.isLite && chat.characterIdFor(c).isNotEmpty)
          {'memberId': groupMemberStoreId(c), 'name': c.name, 'enabled': chat.chaosSwitchFor(chat.characterIdFor(c))},
    ],
  };
}

bool requestManualSpin({required ChatService chat, String? memberId}) {
  if (memberId == null || memberId.isEmpty) {
    return chat.requestManualChanceTime();
  }
  for (final c in chat.groupCharacters) {
    if (groupMemberStoreId(c) != memberId || c.isLite) continue;
    return chat.requestManualChanceTime(memberId: chat.characterIdFor(c));
  }
  return false;
}
