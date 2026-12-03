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
import 'package:front_porch_ai/services/chat/group_lite.dart';
import 'package:front_porch_ai/services/chat/relationship_tiers.dart';

typedef GroupFeeling = ({
  String memberId,
  String name,
  int score,
  int tier,
  String tierName,

  int target,
  double progress,
});

class GroupDynamics {
  const GroupDynamics({required this.tracked, required this.feelings});

  static const none = GroupDynamics(tracked: true, feelings: []);

  final bool tracked;

  final List<GroupFeeling> feelings;

  static GroupDynamics of({
    required CharacterCard focused,
    required List<CharacterCard> roster,
    required Map<String, dynamic>? relationships,
    required String Function(CharacterCard) idOf,
  }) {
    if (focused.isLite) return none;
    if (!shouldTrackInterCharacterAmong(roster)) {
      return const GroupDynamics(tracked: false, feelings: []);
    }
    final selfId = idOf(focused);
    final out = <GroupFeeling>[];
    for (final other in fullGroupCharacters(roster)) {
      final id = idOf(other);
      if (id == selfId) continue;
      final raw = relationships?[id];
      final score = raw is num ? raw.round().clamp(-300, 300) : 0;
      final tier = RelationshipTiers.bondTierFor(score);
      out.add((
        memberId: id,
        name: other.name,
        score: score,
        tier: tier,
        tierName: RelationshipTiers.bondTierLabel(tier),
        target: RelationshipTiers.bondScaleTarget(score.abs()),
        progress: RelationshipTiers.bondScalePercent(score),
      ));
    }
    return GroupDynamics(tracked: true, feelings: out);
  }
}
