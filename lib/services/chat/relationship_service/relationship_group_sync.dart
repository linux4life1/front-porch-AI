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

import '../relationship_service.dart';
import '../relationship_tiers.dart';
import 'relationship_scalars.dart';

class RelationshipGroupSync {
  RelationshipGroupSync(this._h, this._s);

  final RelationshipService _h;
  final RelationshipScalars _s;

  void loadRelationshipScalarsForSpeaker(String charId) {
    final aff = _h.getGroupAffectionScore(charId);
    _s.affectionScore = aff;
    _s.longTermScore = _h.getGroupLongTermScore(charId, defaultValue: aff);
    _s.trustLevel = _h.getGroupTrustLevel(charId);
    _s.activeFixation = _h.getGroupFixation(charId);
    _s.fixationLifespan = _h.getGroupFixationLifespan(charId, defaultValue: 0);
    _s.spatialStance = _h.getGroupSpatialStance(charId);
    _s.withUser = _h.getGroupWithUser?.call(charId);

    final relT = _h.getGroupRelationshipTier(charId, defaultValue: 0);
    _s.relationshipTier = relT != 0 ? relT : RelationshipTiers.bondTierFor(_s.affectionScore);
    final ltT = _h.getGroupLongTermTier(charId, defaultValue: 0);
    _s.longTermTier = ltT != 0 ? ltT : RelationshipTiers.bondTierFor(_s.longTermScore);

    _s.longTermTrust = _h.longTermTrustForMember(charId);
    _s.turnsSinceTrustBreach = _h.getGroupTurnsSinceTrustBreach(charId);
    if (_h.getGroupCounter != null) {
      _s.turnsSinceLongTermCheck = _h.getGroupCounter!(
        charId,
        'turnsSinceLongTermCheck',
        defaultValue: 0,
      );
      _s.shortTermDeltasSummary = _h.getGroupCounter!(
        charId,
        'shortTermDeltasSummary',
        defaultValue: 0,
      );
      _s.turnsSinceTrustCheck = _h.getGroupCounter!(
        charId,
        'turnsSinceTrustCheck',
        defaultValue: 0,
      );
      _s.turnsSinceTrustDecayCheck = _h.getGroupCounter!(
        charId,
        'turnsSinceTrustDecayCheck',
        defaultValue: 0,
      );
      _s.turnsSinceTrustChange = _h.getGroupCounter!(
        charId,
        'turnsSinceTrustChange',
        defaultValue: 0,
      );
      _s.trustCapLevel = _h.getGroupCounter!(
        charId,
        'trustCapLevel',
        defaultValue: 0,
      );
      _s.trustBreachLevel = _h.getGroupCounter!(
        charId,
        'trustBreachLevel',
        defaultValue: 0,
      );
      _s.trustCapHostility = _h.getGroupCounter!(
        charId,
        'trustCapHostility',
        defaultValue: 0,
      );
    }
  }

  void saveRelationshipScalarsToGroup(String charId) {
    _h.setGroupAffectionScore(charId, _s.affectionScore);
    _h.setGroupLongTermScore(charId, _s.longTermScore);
    _h.setGroupTrustLevel(charId, _s.trustLevel);

    _h.setGroupFixation(charId, _s.activeFixation);
    _h.setGroupFixationLifespan(charId, _s.fixationLifespan);
    _h.setGroupSpatialStance(charId, _s.spatialStance);
    _h.setGroupWithUser?.call(charId, _s.withUser);

    _h.setGroupRelationshipTier(charId, _s.relationshipTier);
    _h.setGroupLongTermTier(charId, _s.longTermTier);

    _h.setGroupLongTermTrust?.call(charId, _s.longTermTrust);

    if (_h.setGroupCounter != null) {
      _h.setGroupCounter!(
        charId,
        'turnsSinceLongTermCheck',
        _s.turnsSinceLongTermCheck,
      );
      _h.setGroupCounter!(
        charId,
        'shortTermDeltasSummary',
        _s.shortTermDeltasSummary,
      );
      _h.setGroupCounter!(
        charId,
        'turnsSinceTrustCheck',
        _s.turnsSinceTrustCheck,
      );
      _h.setGroupCounter!(
        charId,
        'turnsSinceTrustDecayCheck',
        _s.turnsSinceTrustDecayCheck,
      );
      _h.setGroupCounter!(
        charId,
        'turnsSinceTrustChange',
        _s.turnsSinceTrustChange,
      );
      _h.setGroupCounter!(charId, 'trustCapLevel', _s.trustCapLevel);
      _h.setGroupCounter!(charId, 'trustBreachLevel', _s.trustBreachLevel);
      _h.setGroupCounter!(
        charId,
        'turnsSinceTrustBreach',
        _s.turnsSinceTrustBreach,
      );
      _h.setGroupCounter!(charId, 'trustCapHostility', _s.trustCapHostility);
    }
  }
}
