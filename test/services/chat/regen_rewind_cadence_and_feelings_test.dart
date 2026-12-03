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

class _Harness {
  _Harness({this.isGroup = true, this.trackInter = true});

  final bool isGroup;
  final bool trackInter;
  final String speaker = 'aerin';

  final aff = <String, int>{};
  final inter = <String, Map<String, int>>{};
  final counters = <String, Map<String, int>>{};

  String recentExchange = '';

  late final RelationshipService svc = RelationshipService(
    onNotify: () {},
    onSaveChat: () async {},
    getIsGroupActive: () => isGroup,
    getObserverMode: () => false,
    getGroupCharacterCount: () => 2,
    getShouldTrackInterCharacterRelationships: () => isGroup && trackInter,
    getCurrentSpeakerIdForRealism: () => isGroup ? speaker : '',
    getCurrentGroupMemberIds: () => const {'aerin', 'bo'},
    getOtherGroupMemberIds: (self) => ['aerin', 'bo'].where((id) => id != self).toList(),
    getOtherGroupMemberIdToLowerName: (self) => {
      for (final id in ['aerin', 'bo'])
        if (id != self) id: id,
    },
    getRecentExchangeLowerText: () => recentExchange,
    getMessageCount: () => 8,
    getIsGroupRealismActive: () => isGroup,
    getGroupAffectionScore: (id, {int defaultValue = 0}) => aff[id] ?? defaultValue,
    setGroupAffectionScore: (id, v) => aff[id] = v,
    getGroupLongTermScore: (id, {int defaultValue = 0}) => defaultValue,
    setGroupLongTermScore: (_, _) {},
    getGroupTrustLevel: (id, {int defaultValue = 0}) => defaultValue,
    setGroupTrustLevel: (_, _) {},
    getGroupFixation: (id, {String defaultValue = ''}) => defaultValue,
    setGroupFixation: (_, _) {},
    getGroupFixationLifespan: (id, {int defaultValue = 0}) => defaultValue,
    setGroupFixationLifespan: (_, _) {},
    getGroupRelationshipTier: (id, {int defaultValue = 0}) => defaultValue,
    setGroupRelationshipTier: (_, _) {},
    getGroupLongTermTier: (id, {int defaultValue = 0}) => defaultValue,
    setGroupLongTermTier: (_, _) {},
    getGroupSpatialStance: (id, {String defaultValue = ''}) => defaultValue,
    setGroupSpatialStance: (_, _) {},
    getGroupInterCharacterRelationships: (id) => inter[id] ?? const {},
    setGroupInterCharacterRelationships: (id, rels) => inter[id] = Map<String, int>.from(rels),
    getGroupCounter: (id, key, {int defaultValue = 0}) => counters[id]?[key] ?? defaultValue,
    setGroupCounter: (id, key, v) => (counters[id] ??= <String, int>{})[key] = v,
  );

  int get cadence => counters[speaker]?['turnsSinceDecayCheck'] ?? 0;
  Map<String, int> get feelings => inter[speaker] ?? const {};
}

void main() {
  group('a group regen puts back the two registers that are not scalars', () {
    test('the hidden feelings return to what they were before the turn', () {
      final h = _Harness()..inter['aerin'] = {'bo': 0};

      final stamped = h.svc.captureCadenceAndFeelings();

      h.recentExchange = 'bo is a wonderful friend and i adore them';
      h.svc.updateInterCharacterFeelingsFromRecentExchange('aerin');
      expect(
        h.feelings['bo'],
        4,
        reason:
            'precondition: the sweep must actually have moved something, '
            'otherwise this test proves nothing about putting it back',
      );

      h.svc.restoreFromMessageState(stamped, groupSpeakerId: 'aerin');

      expect(
        h.feelings['bo'],
        0,
        reason:
            'the rejected turn\'s feeling change survived the regen. Press '
            'Regenerate twenty times and these two characters drift from '
            'strangers to friends with nothing the user did causing it',
      );
    });

    test('twenty regens leave no trace, instead of twenty steps of drift', () {
      final h = _Harness()..inter['aerin'] = {'bo': 0};
      final stamped = h.svc.captureCadenceAndFeelings();

      for (var i = 0; i < 20; i++) {
        h.recentExchange = 'bo said something nice and good';
        h.svc.updateInterCharacterFeelingsFromRecentExchange('aerin');
        h.svc.restoreFromMessageState(stamped, groupSpeakerId: 'aerin');
      }

      expect(
        h.feelings['bo'],
        0,
        reason:
            'unrewound, twenty presses at +2 each would sit at +40 — past '
            'the +25 band, so the generation prompt would have started '
            'calling them "warm and friendly toward" each other',
      );
    });

    test('regen overlays rejected-turn feelings only — not cadence (P1.10)', () {
      final h = _Harness()..inter['aerin'] = {'bo': 8};

      final previousStamp = {
        'interCharacterRelationships': {'bo': 0},
        'turnsSinceDecayCheck': 9, // start of rejected turn (pre its decay)
      };
      final rejectedStamp = {
        'interCharacterRelationships': {'bo': 4}, // pre post-gen sweep
        'turnsSinceDecayCheck': 0, // post-decay of rejected turn (fired)
        'affectionScore': 50, // noise — must not ride the patch
      };

      h.svc.restoreFromMessageState(previousStamp, groupSpeakerId: 'aerin');
      expect(h.feelings['bo'], 0);
      expect(h.cadence, 9);

      final patch = rejectedTurnRewindPatch(rejectedStamp);
      expect(patch.keys.toSet(), {
        'interCharacterRelationships',
      }, reason: 'patch must be feelings-only; cadence is a re-decay input');
      expect(patch.containsKey('turnsSinceDecayCheck'), isFalse);
      h.svc.restoreFromMessageState(patch, groupSpeakerId: 'aerin');
      expect(h.feelings['bo'], 4, reason: 'feelings from rejected stamp');
      expect(h.cadence, 9, reason: 'cadence must still be previous stamp after feelings overlay');

      h.svc.applyShortTermDecay();
      expect(h.cadence, 0, reason: '9→10 fires and resets — same as original turn N');
    });

    test('the decay cadence is rewound too, so no regen burns a free turn', () {
      final h = _Harness()..aff['aerin'] = 50;
      (h.counters['aerin'] ??= {})['turnsSinceDecayCheck'] = 7;

      final stamped = h.svc.captureCadenceAndFeelings();
      expect(stamped['turnsSinceDecayCheck'], 7);

      h.svc.applyShortTermDecay(); // the turn happens
      expect(h.cadence, 8, reason: 'precondition: the turn advanced it');

      h.svc.restoreFromMessageState(stamped, groupSpeakerId: 'aerin');
      expect(
        h.cadence,
        7,
        reason:
            'each regen used to advance the cadence permanently, so every '
            'tenth press silently spent a -1 bond that was never refunded',
      );
    });

    test('rewinding one member does not touch another member', () {
      final h = _Harness()
        ..inter['aerin'] = {'bo': 0}
        ..inter['bo'] = {'aerin': 30};
      final stamped = h.svc.captureCadenceAndFeelings(); // speaker is aerin

      h.recentExchange = 'bo is awful and rude';
      h.svc.updateInterCharacterFeelingsFromRecentExchange('aerin');
      h.svc.restoreFromMessageState(stamped, groupSpeakerId: 'aerin');

      expect(h.inter['bo']?['aerin'], 30, reason: 'Bo was never regenerated');
    });
  });

  group('the restore refuses rather than guesses', () {
    test('a group restore with no speaker id changes nothing', () {
      final h = _Harness()..inter['aerin'] = {'bo': 12};
      (h.counters['aerin'] ??= {})['turnsSinceDecayCheck'] = 3;

      h.svc.restoreFromMessageState({
        'turnsSinceDecayCheck': 99,
        'interCharacterRelationships': {'bo': -99},
      });

      expect(h.feelings['bo'], 12);
      expect(h.cadence, 3);
    });

    test('a message stamped before these keys existed restores nothing', () {
      final h = _Harness()..inter['aerin'] = {'bo': 12};
      (h.counters['aerin'] ??= {})['turnsSinceDecayCheck'] = 3;

      h.svc.restoreFromMessageState({'affectionScore': 40, 'trustLevel': 10}, groupSpeakerId: 'aerin');

      expect(h.feelings['bo'], 12);
      expect(h.cadence, 3);
      expect(h.svc.affectionScore, 40, reason: 'the scalars still restore');
    });
  });

  group('1:1 shares the mechanism rather than owning a parallel one', () {
    test('the cadence rewinds through the scalar, with no group map', () {
      final h = _Harness(isGroup: false);
      for (var i = 0; i < 4; i++) {
        h.svc.applyShortTermDecay();
      }

      final stamped = h.svc.captureCadenceAndFeelings();
      expect(stamped['turnsSinceDecayCheck'], 4);

      h.svc.applyShortTermDecay();
      expect(h.svc.captureCadenceAndFeelings()['turnsSinceDecayCheck'], 5);

      h.svc.restoreFromMessageState(stamped);
      expect(
        h.svc.captureCadenceAndFeelings()['turnsSinceDecayCheck'],
        4,
        reason:
            '1:1 regen never rewound this either — it restored '
            '_moodDecayCounter, which nothing read',
      );
    });

    test('1:1 regen: previous stamp + re-decay, patch emits nothing without feelings', () {
      final h = _Harness(isGroup: false);
      h.svc.restoreFromMessageState({'turnsSinceDecayCheck': 9});
      expect(h.svc.captureCadenceAndFeelings()['turnsSinceDecayCheck'], 9);

      final patch = rejectedTurnRewindPatch({
        'turnsSinceDecayCheck': 0, // would be wrong if applied
      });
      expect(patch, isEmpty, reason: '1:1 stamps have no feelings key');

      h.svc.applyShortTermDecay();
      expect(
        h.svc.captureCadenceAndFeelings()['turnsSinceDecayCheck'],
        0,
        reason: '9→10 fire+reset; must not start from rejected post-decay 0',
      );
    });

    test('a 1:1 snapshot carries no inter-character key at all', () {
      final h = _Harness(isGroup: false);
      expect(h.svc.captureCadenceAndFeelings().containsKey('interCharacterRelationships'), isFalse);
    });

    test('a group larger than the tracking cap carries no key either', () {
      final h = _Harness(trackInter: false)..inter['aerin'] = {'bo': 5};
      expect(h.svc.captureCadenceAndFeelings().containsKey('interCharacterRelationships'), isFalse);
    });
  });
}
