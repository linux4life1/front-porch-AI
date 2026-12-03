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

import 'package:front_porch_ai/database/database.dart' show GrowthMomentData, GrowthRingData;
import 'package:front_porch_ai/services/chat/growth_milestones.dart';

export 'package:front_porch_ai/services/chat/doors/realism/bogey_link_api.dart';
export 'package:front_porch_ai/services/chat/doors/realism/milestone_view.dart';
import 'package:front_porch_ai/services/chat_service.dart';

extension ChatServiceMilestones on ChatService {
  bool get milestoneReplaying => realism.milestoneSurface.replaying;

  Future<MilestoneOutcome> answerMilestone(String id, {required bool accept}) =>
      realism.milestoneSurface.answer(id, accept: accept);

  Future<void> replayMilestone(String id) => realism.milestoneSurface.replay(id);

  void dismissMilestone() => realism.milestoneSurface.dismiss();

  int get milestoneRevision => realism.milestoneSurface.revision;

  MilestoneView milestoneViewOf(GrowthMomentData m) {
    GrowthRingData? ring;
    for (final r in realism.growthDesk.growthRingsForOwner(m.characterId)) {
      if (r.id == m.ringId) ring = r;
    }
    return MilestoneView.of(m, ring: ring, ownerName: milestoneOwnerName(m.characterId), inGroup: activeGroup != null);
  }

  Future<List<MilestoneView>> milestoneViewsFor(String ownerId) async => [
    for (final m in await milestonesForOwner(ownerId)) milestoneViewOf(m),
  ];

  Future<List<GrowthMomentData>> milestonesForOwner(String ownerId) async {
    final session = currentSessionId;
    if (session == null) return const [];
    return realism.growthMilestones.momentsFor(session, characterId: ownerId);
  }

  String milestoneOwnerName(String characterId) {
    final active = activeCharacter;
    if (active != null && characterIdFor(active) == characterId) {
      return active.name;
    }
    for (final c in groupCharacters) {
      if (characterIdFor(c) == characterId) return c.name;
    }
    return '';
  }
}
