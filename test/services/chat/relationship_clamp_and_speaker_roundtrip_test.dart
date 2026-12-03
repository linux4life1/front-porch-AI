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

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/services/chat/relationship_service.dart';

RelationshipService _svc({
  bool isGroup = true,
  Map<String, int>? affection,
  Map<String, int>? longTerm,
  Map<String, int>? trust,
  Map<String, String>? fixation,
  Map<String, int>? fixLifespan,
  Map<String, int>? relTier,
  Map<String, int>? longTier,
  Map<String, String>? spatial,
}) {
  final gAff = affection ?? <String, int>{};
  final gLT = longTerm ?? <String, int>{};
  final gTrust = trust ?? <String, int>{};
  final gFix = fixation ?? <String, String>{};
  final gFixLife = fixLifespan ?? <String, int>{};
  final gRTier = relTier ?? <String, int>{};
  final gLTTier = longTier ?? <String, int>{};
  final gSpat = spatial ?? <String, String>{};
  final gInter = <String, Map<String, int>>{};

  return RelationshipService(
    onNotify: () {},
    onSaveChat: () async {},
    getIsGroupActive: () => isGroup,
    getObserverMode: () => false,
    getGroupCharacterCount: () => 2,
    getShouldTrackInterCharacterRelationships: () => false,
    getCurrentSpeakerIdForRealism: () => '',
    getCurrentGroupMemberIds: () => const {},
    getOtherGroupMemberIds: (_) => const [],
    getOtherGroupMemberIdToLowerName: (_) => const {},
    getRecentExchangeLowerText: () => '',
    getMessageCount: () => 0,
    getIsGroupRealismActive: () => isGroup,
    getGroupAffectionScore: (id, {int defaultValue = 0}) => gAff[id] ?? defaultValue,
    setGroupAffectionScore: (id, v) => gAff[id] = v,
    getGroupLongTermScore: (id, {int defaultValue = 0}) => gLT[id] ?? defaultValue,
    setGroupLongTermScore: (id, v) => gLT[id] = v,
    getGroupTrustLevel: (id, {int defaultValue = 0}) => gTrust[id] ?? defaultValue,
    setGroupTrustLevel: (id, v) => gTrust[id] = v,
    getGroupFixation: (id, {String defaultValue = ''}) => gFix[id] ?? defaultValue,
    setGroupFixation: (id, v) => gFix[id] = v,
    getGroupFixationLifespan: (id, {int defaultValue = 0}) => gFixLife[id] ?? defaultValue,
    setGroupFixationLifespan: (id, v) => gFixLife[id] = v,
    getGroupRelationshipTier: (id, {int defaultValue = 0}) => gRTier[id] ?? defaultValue,
    setGroupRelationshipTier: (id, v) => gRTier[id] = v,
    getGroupLongTermTier: (id, {int defaultValue = 0}) => gLTTier[id] ?? defaultValue,
    setGroupLongTermTier: (id, v) => gLTTier[id] = v,
    getGroupSpatialStance: (id, {String defaultValue = ''}) => gSpat[id] ?? defaultValue,
    setGroupSpatialStance: (id, v) => gSpat[id] = v,
    getGroupInterCharacterRelationships: (id) => gInter[id] ?? const {},
    setGroupInterCharacterRelationships: (id, rels) => gInter[id] = Map<String, int>.from(rels),
  );
}

void main() {
  group('clamp boundaries on the DELTA path (not just the seed path)', () {
    test('bond cannot be pushed past +300 or below -300', () {
      final up = _svc()..seedFromCardV2OrExt(shortTermBond: 0, longTermBond: 0, trustLevel: 0);
      up.applyScoreDelta(9999);
      expect(up.affectionScore, 300, reason: 'bond ceiling is +300');

      final down = _svc()..seedFromCardV2OrExt(shortTermBond: 0, longTermBond: 0, trustLevel: 0);
      down.applyScoreDelta(-9999);
      expect(down.affectionScore, -300, reason: 'bond floor is -300');
    });

    test('bond clamps from an already-high base, not just from zero', () {
      final svc = _svc()..seedFromCardV2OrExt(shortTermBond: 295, longTermBond: 0, trustLevel: 0);
      svc.applyScoreDelta(50);
      expect(svc.affectionScore, 300);
    });

    test('trust cannot be pushed past +100 or below -100', () {
      final up = _svc()..seedFromCardV2OrExt(shortTermBond: 0, longTermBond: 0, trustLevel: 0);
      up.applyTrustDelta(9999);
      expect(up.trustLevel, 100, reason: 'trust ceiling is +100');

      final down = _svc()..seedFromCardV2OrExt(shortTermBond: 0, longTermBond: 0, trustLevel: 0);
      down.applyTrustDelta(-9999);
      expect(down.trustLevel, -100, reason: 'trust floor is -100');
    });

    test('trust and bond do NOT share a scale', () {
      final svc = _svc()..seedFromCardV2OrExt(shortTermBond: 0, longTermBond: 0, trustLevel: 0);
      svc.applyScoreDelta(200);
      svc.applyTrustDelta(200);
      expect(svc.affectionScore, 200, reason: 'bond has room at 200');
      expect(svc.trustLevel, 100, reason: 'trust does not');
    });

    test('the seed path clamps to the same bounds', () {
      final svc = _svc()..seedFromCardV2OrExt(shortTermBond: 9999, longTermBond: -9999, trustLevel: 9999);
      expect(svc.affectionScore, 300);
      expect(svc.longTermScore, -300);
      expect(svc.trustLevel, 100);
    });
  });

  group('per-speaker save/load round trip', () {
    test('every field written by save comes back through load', () {
      final svc = _svc();
      svc.loadScalars(
        affectionScore: 123,
        longTermScore: 45,
        trustLevel: -67,
        activeFixation: 'her laugh',
        fixationLifespan: 5,
        spatialStance: 'close',
      );

      svc.saveRelationshipScalarsToGroup('alice');

      svc.loadScalars(affectionScore: 0, longTermScore: 0, trustLevel: 0);
      expect(svc.affectionScore, 0);
      expect(svc.longTermScore, 0);
      expect(svc.trustLevel, 0);
      expect(svc.activeFixation, isEmpty);
      expect(svc.fixationLifespan, 0);
      expect(
        svc.spatialStance,
        isEmpty,
        reason:
            'the omitted-field defaults must clear, or the round trip '
            'below proves nothing',
      );

      svc.loadRelationshipScalarsForSpeaker('alice');

      expect(svc.affectionScore, 123);
      expect(svc.longTermScore, 45);
      expect(svc.trustLevel, -67);
      expect(svc.activeFixation, 'her laugh');
      expect(svc.fixationLifespan, 5);
      expect(svc.spatialStance, 'close');
      expect(svc.relationshipTier, RelationshipService.bondTierFor(123));
      expect(svc.longTermTier, RelationshipService.bondTierFor(45));
    });

    test('two members keep separate state — no bleed between speakers', () {
      final svc = _svc();

      svc.loadScalars(
        affectionScore: 200,
        longTermScore: 150,
        trustLevel: 80,
        activeFixation: 'alice-thing',
        fixationLifespan: 7,
        spatialStance: 'close',
      );
      svc.saveRelationshipScalarsToGroup('alice');

      svc.loadScalars(
        affectionScore: -50,
        longTermScore: -20,
        trustLevel: -10,
        activeFixation: 'bob-thing',
        fixationLifespan: 2,
        spatialStance: 'distant',
      );
      svc.saveRelationshipScalarsToGroup('bob');

      Map<String, Object?> snapshot() => {
        'affection': svc.affectionScore,
        'longTerm': svc.longTermScore,
        'trust': svc.trustLevel,
        'fixation': svc.activeFixation,
        'lifespan': svc.fixationLifespan,
        'stance': svc.spatialStance,
      };

      const alice = {
        'affection': 200,
        'longTerm': 150,
        'trust': 80,
        'fixation': 'alice-thing',
        'lifespan': 7,
        'stance': 'close',
      };
      const bob = {
        'affection': -50,
        'longTerm': -20,
        'trust': -10,
        'fixation': 'bob-thing',
        'lifespan': 2,
        'stance': 'distant',
      };

      svc.loadRelationshipScalarsForSpeaker('alice');
      expect(snapshot(), alice);

      svc.loadRelationshipScalarsForSpeaker('bob');
      expect(snapshot(), bob);

      svc.loadRelationshipScalarsForSpeaker('alice');
      expect(snapshot(), alice, reason: 'alice must be untouched by bob having spoken');
    });

    test('a CLEARED fixation propagates — not just a set one', () {
      final svc = _svc();
      svc.loadScalars(
        affectionScore: 10,
        longTermScore: 10,
        trustLevel: 10,
        activeFixation: 'something',
        spatialStance: 'close',
      );
      svc.saveRelationshipScalarsToGroup('alice');

      svc.loadScalars(affectionScore: 10, longTermScore: 10, trustLevel: 10);
      svc.saveRelationshipScalarsToGroup('alice');

      svc.loadRelationshipScalarsForSpeaker('alice');
      expect(svc.activeFixation, isEmpty, reason: 'the clear must persist');
      expect(svc.spatialStance, isEmpty);
    });

    test('a member with no stored long-term falls back to their bond', () {
      final svc = _svc(affection: {'newbie': 88});
      svc.loadRelationshipScalarsForSpeaker('newbie');
      expect(svc.affectionScore, 88);
      expect(svc.longTermScore, 88);
    });
  });
}
