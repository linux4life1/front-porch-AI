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

import 'package:front_porch_ai/database/database.dart' show GrowthRingData;

import 'growth_boons_bogies.dart';
import 'growth_milestones.dart';
import 'growth_store.dart';

abstract final class GrowthBbExpiry {
  static const String wear = 'wear';

  static const String request = 'request';

  static Future<void> offer(GrowthMilestones milestones, GrowthRingData ring, {required String reason}) {
    if (!BoonsBogies.isBoonOrBogey(ring)) return Future.value();
    final bogey = BoonsBogies.isBogey(ring);
    return milestones
        .propose(
          sessionId: ring.sessionId,
          characterId: ring.characterId,
          kind: bogey ? MilestoneKind.bogeyFaded : MilestoneKind.boonFaded,
          ringId: ring.id,
          proposal: MilestoneProposal(
            text: ring.content,
            category: bogey ? BoonsBogies.kCategoryBogey : 'skill',
            sourcePositions: GrowthStore.receiptsOf(ring),
            reason: reason,
          ),
        )
        .then((_) {});
  }
}
