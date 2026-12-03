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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/prompt_injection.dart';

void main() {
  String block({required bool engineOn, bool clockRunning = true}) {
    final card = CharacterCard(
      name: 'Alice',
      frontPorchExtensions: FrontPorchExtensions(
        ambitions: ['open her own bakery'],
        likes: ['thunderstorms'],
        dislikes: ['being interrupted'],
        inventory: {
          'worn': ['flour-dusted apron'],
          'carrying': ['shop keys'],
        },
      ),
    );

    final rel =
        RelationshipService(
          onNotify: () {},
          onSaveChat: () async {},
          getIsGroupActive: () => false,
          getObserverMode: () => true,
          getGroupCharacterCount: () => 0,
          getShouldTrackInterCharacterRelationships: () => false,
          getCurrentSpeakerIdForRealism: () => '',
          getCurrentGroupMemberIds: () => const {},
          getOtherGroupMemberIds: (_) => const [],
          getOtherGroupMemberIdToLowerName: (_) => const {},
          getRecentExchangeLowerText: () => '',
          getMessageCount: () => 0,
          getIsGroupRealismActive: () => false,
          getGroupAffectionScore: (id, {defaultValue = 0}) => defaultValue,
          getGroupRelationshipTier: (id, {defaultValue = 0}) => defaultValue,
          setGroupRelationshipTier: (id, v) {},
          getGroupLongTermTier: (id, {defaultValue = 0}) => defaultValue,
          setGroupLongTermTier: (id, v) {},
          getGroupSpatialStance: (id, {defaultValue = ''}) => defaultValue,
          setGroupSpatialStance: (id, v) {},
          getGroupInterCharacterRelationships: (id) => const {},
          setGroupInterCharacterRelationships: (id, m) {},
          setGroupAffectionScore: (id, v) {},
          getGroupLongTermScore: (id, {defaultValue = 0}) => defaultValue,
          setGroupLongTermScore: (id, v) {},
          getGroupTrustLevel: (id, {defaultValue = 0}) => defaultValue,
          setGroupTrustLevel: (id, v) {},
          getGroupFixation: (id, {defaultValue = ''}) => defaultValue,
          setGroupFixation: (id, v) {},
          getGroupFixationLifespan: (id, {defaultValue = 0}) => defaultValue,
          setGroupFixationLifespan: (id, v) {},
        )..loadScalars(
          affectionScore: 60,
          longTermScore: 60,
          trustLevel: 60,
          activeFixation: 'the letter she never sent',
          fixationLifespan: 5,
          spatialStance: 'leaning against the counter',
        );

    final nsfw =
        NsfwService(
          getGroupInt: (id, key, {defaultValue = 0}) => defaultValue,
          getGroupValue: (id, key) => null,
          setGroupValue: (id, key, v) {},
        )..loadNsfwScalars(
          nsfwCooldownEnabled: true,
          arousalLevel: 0,
          refractory: const Refractory(minutes: 30, total: 60, opened: true),
        );

    final sim =
        NeedsSimulation(
          onNotify: () {},
          onSaveChat: () async {},
          getTimeOfDay: () => 'evening',
          getRealismEnabled: () => engineOn,
          getObserverMode: () => true,
          getCurrentSpeakerIdForRealism: () => '',
          getIsGroupNonObserverMode: () => false,
          getGroupNeeds: (_) => const {},
          setGroupNeeds: (_, _) {},
          getEnjoysLowHygiene: () => false,
          getNeedsSimEnabled: () => engineOn,
        )..restoreFromSnapshot({
          'vector': {'hunger': 5},
        });

    const day = DailyWeather(condition: WeatherCondition.rain, temp: TempBand.cool, season: 'spring');

    return RealismStateInjection(
      relationshipInjection: RelationshipInjection(
        relationshipService: rel,
        getRealismEnabled: () => engineOn,
        getIsGroupNonObserverMode: () => false,
        getCurrentSpeakerIdForRealism: () => '',
        getGroupCharacters: () => const [],
        getActiveCharacter: () => card,
        getShouldTrackInterCharacterRelationships: () => false,
        getGroupInt: (id, key, {defaultValue = 0}) => defaultValue,
        getCharacterIdFromCard: (c) => c.name,
        getInterCharacterRelationships: (_) => const {},
      ),
      emotionInjection: EmotionInjection(
        getRealismEnabled: () => engineOn,
        getCharacterEmotion: () => 'wistful',
        getEmotionIntensity: () => 'moderate',
      ),
      timeInjection: TimeInjection(
        timeService: TimeService(
          onNotify: () {},
          onSaveChat: () async {},
          onSetPendingRealismMetadata: (_, _) {},
          onPatchLastMessageRealismState: (_, _, _) {},
        ),
      ),
      weatherInjection: WeatherInjection(
        getWeather: () =>
            const SegmentWeather(day: day, segment: DaySegment.evening, condition: WeatherCondition.rain, tempC: 9),
        getPreviousSegment: () => null,
        getUpcoming: () => null,
      ),
      ambitionInjection: AmbitionInjection(
        ambitionService: AmbitionService(
          journalStore: JournalStore(getDb: () => null),
          growthStore: GrowthStore(getDb: () => null),
          fireEval: (_) async => null,
          getMaxCards: () => 30,
        ),
        getSessionId: () => 's-order',
        getActiveCharacter: () => card,
        getIsGroupNonObserverMode: () => false,
        getCurrentSpeakerIdForRealism: () => '',
        getGroupCharacters: () => const [],
        getCharacterIdFromCard: (c) => c.name,
      ),
      preferencesInjection: PreferencesInjection(
        getActiveCharacter: () => card,
        getIsGroupNonObserverMode: () => false,
        getCurrentSpeakerIdForRealism: () => '',
        getGroupCharacters: () => const [],
        getCharacterIdFromCard: (c) => c.name,
        getNsfwEnabled: () => false,
      ),
      inventoryInjection: InventoryInjection(
        getActiveCharacter: () => card,
        getIsGroupNonObserverMode: () => false,
        getCurrentSpeakerIdForRealism: () => '',
        getGroupCharacters: () => const [],
        getCharacterIdFromCard: (c) => c.name,
        getCurrentDay: () => 0,
        getPockets: (_) =>
            Pockets(worn: [const PocketItem('flour-dusted apron')], carrying: [const PocketItem('shop keys')]),
      ),
      promiseDebtInjection: PromiseDebtInjection(
        promiseDebtService: PromiseDebtService(
          journalStore: JournalStore(getDb: () => null),
          fireEval: (_) async => null,
          getMaxCards: () => 30,
          applyTrustDelta: (_) {},
          applyBondDelta: (_) {},
        ),
        getSessionId: () => null,
        getActiveCharacter: () => card,
        getIsGroupNonObserverMode: () => false,
        getCurrentSpeakerIdForRealism: () => '',
        getGroupCharacters: () => const [],
        getCharacterIdFromCard: (c) => c.name,
        getUserName: () => 'You',
      ),
      behavioralInjection: BehavioralInjection(relationshipService: rel, getRealismEnabled: () => engineOn),
      nsfwInjection: NsfwInjection(
        nsfwService: nsfw,
        getRealismEnabled: () => engineOn,
        getActiveCharacter: () => card,
        getIsGroupNonObserverMode: () => false,
        getCurrentSpeakerIdForRealism: () => '',
        getGroupCharacters: () => const [],
        getCharacterIdFromCard: (c) => c.name,
      ),
      needsInjection: NeedsInjection(
        needsSimulation: sim,
        getNeedsSimEnabled: () => engineOn,
        getRealismEnabled: () => engineOn,
        getIsGroupNonObserverMode: () => false,
        getCurrentSpeakerIdForRealism: () => '',
        getGroupCharacters: () => const [],
        getEnjoysLowHygiene: () => false,
        getGroupNeeds: (_) => const {},
        getCharacterIdFromCard: (c) => c.name,
      ),
      getRealismEnabled: () => engineOn,
      getClockRunningOverride: () => clockRunning,
      getAbsenceNote: () => '(Out of story: about two days has passed.)',
      getStandingMood: () => '[Before this conversation started, they slept badly.]',
      getIsGroupNonObserverMode: () => false,
      getCurrentSpeakerIdForRealism: () => '',
      getGroupCharacters: () => const [],
      getActiveCharacter: () => card,
      getCharacterIdFromCard: (c) => c.name,
    ).buildRealismStateInjection();
  }

  group('with the Realism Engine OFF', () {
    late String txt;
    setUp(() => txt = block(engineOn: false));

    test('Pockets & Wardrobe still reaches the model', () {
      expect(
        txt,
        contains('flour-dusted apron'),
        reason:
            'Porch Life calls this one "works alone", and it bills a model '
            'request every turn — a user paying for it with the engine off was '
            'getting nothing at all in the prompt',
      );
      expect(txt, contains('shop keys'));
    });

    test('Likes & Dislikes still reaches the model', () {
      expect(
        txt,
        contains('thunderstorms'),
        reason:
            'the fragment is literally commented "DELIBERATELY NOT '
            'REALISM-GATED" and was sitting inside the realism gate',
      );
      expect(txt, contains('being interrupted'));
    });

    test('Ambitions still reach the model', () {
      expect(txt, contains('open her own bakery'));
    });

    test('the real-absence note still reaches the model', () {
      expect(txt, contains('Out of story:'));
    });

    test('the standing mood still reaches the model', () {
      expect(txt, contains('Before this conversation started'));
    });

    test('the block is not empty', () {
      expect(
        txt.trim(),
        isNotEmpty,
        reason:
            'the entire block used to be skipped with the engine off, so '
            'every one of these fragments was built and thrown away',
      );
    });
  });

  test('the story clock reaches the model with the engine off', () {
    expect(block(engineOn: false, clockRunning: true), contains('day 1 of the story'));
  });

  test('with no clock running, the time line stays out', () {
    expect(block(engineOn: false, clockRunning: false), isNot(contains('day 1 of the story')));
  });

  group('the engine fragments are unaffected', () {
    test('with the engine off they stay out', () {
      final txt = block(engineOn: false);

      expect(txt, isNot(contains('leaning against the counter')));
      expect(
        txt,
        isNot(contains('Hunger:')),
        reason:
            'Needs genuinely require the engine — un-gating the block must '
            'not start narrating hunger in a chat that is not simulating it',
      );
      expect(txt, isNot(contains('the letter she never sent')));
      expect(txt, isNot(contains('Mood: Wistful')));
    });

    test('with the engine on they come back, alongside the independent ones', () {
      final txt = block(engineOn: true);

      expect(txt, contains('leaning against the counter'));
      expect(txt, contains('Mood: Wistful'));
      expect(txt, contains('flour-dusted apron'));
      expect(txt, contains('thunderstorms'));
    });
  });
}
