// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Tests for the words-only prompt_injection fragment builders + the
// RealismStateInjection composer.
//
// The load-bearing invariants:
//  * NO simulation scalars in any generation-facing fragment (no x/100, no
//    points, no turn counts; the only digit allowed in the composed block is
//    the scene-time "day N").
//  * Salience gating: sated/neutral/inactive systems emit NOTHING.
//  * 1:1 ↔ group parity: ONE tension ladder for both modes (group hostility
//    regression), per-speaker hygiene-inversion selection in groups.
//  * The calm house register (no ALL-CAPS instruction walls — chaos included).
//  * Trust tier 0 folds into the bond line instead of vanishing.

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/services/chat/chaos_mode_service.dart';
import 'package:front_porch_ai/services/chat/mood_effects.dart';
import 'package:front_porch_ai/services/chat/mood_physics.dart';
import 'package:front_porch_ai/services/chat/needs_simulation.dart';
import 'package:front_porch_ai/services/chat/nsfw_service.dart';
import 'package:front_porch_ai/services/chat/refractory.dart';
import 'package:front_porch_ai/services/chat/relationship_service.dart';
import 'package:front_porch_ai/services/chat/realism_prompt_builder.dart';
import 'package:front_porch_ai/services/chat/realism_prompt_builder/realism_prompt_fragments.dart';
import 'package:front_porch_ai/services/chat/time_service.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/author_note_builder.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/relationship_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/emotion_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/behavioral_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/time_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/weather_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/ambition_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/inventory_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/preferences_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/promise_debt_injection.dart';
import 'package:front_porch_ai/services/chat/ambition_service.dart';
import 'package:front_porch_ai/services/chat/objective_fixation.dart';
import 'package:front_porch_ai/services/chat/promise_debt_service.dart';
import 'package:front_porch_ai/services/chat/growth_store.dart';
import 'package:front_porch_ai/services/chat/journal_store.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/nsfw_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/chaos_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/needs_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/realism_state_injection.dart';
import 'package:front_porch_ai/models/needs_impact.dart';

// ── Shared factories ────────────────────────────────────────────────────────

dynamic _mkObj(String goal, {int depth = 3, bool primary = true}) => {
  'objective': goal, 'injectionDepth': depth, 'isPrimary': primary,
};

List<Map<String, dynamic>> _mkTasks(
  String current, {
  List<String> completed = const [],
}) => [
  ...completed.map((c) => {'description': c, 'completed': true}), if (current.isNotEmpty) {'description': current, 'completed': false},
];

AuthorNoteBuilder createTestAuthorNote({List<dynamic>? activeObjectives}) {
  final objs = activeObjectives ?? [];
  return AuthorNoteBuilder(
    getActiveObjectives: () => objs, getPrimaryObjective: () => objs.firstWhere(
      (o) => (o['isPrimary'] ?? true) == true, orElse: () => null,
    ), tasksForObjective: (o) =>
        (o is Map ? (o['tasks'] as List<Map<String, dynamic>>?) : null) ?? _mkTasks('step1'),
    getSecondaryObjectives: () =>
        objs.where((o) => (o['isPrimary'] ?? true) == false).toList(),
  );
}

RelationshipService createTestRelSvc({
  Map<String, Map<String, dynamic>>? groupRealism, bool isGroupNonObs = false, String speakerId = 'c1', List<CharacterCard> chars = const [], bool trackInter = true,
}) {
  final g = groupRealism ?? {};
  return RelationshipService(
    onNotify: () {}, onSaveChat: () async {}, getIsGroupActive: () => isGroupNonObs, getObserverMode: () => !isGroupNonObs, getGroupCharacterCount: () => chars.length,
    getShouldTrackInterCharacterRelationships: () => trackInter, getCurrentSpeakerIdForRealism: () => speakerId, getCurrentGroupMemberIds: () => chars.map((c) => c.name).toSet(),
    getOtherGroupMemberIds: (s) =>
        chars.where((c) => c.name != s).map((c) => c.name).toList(),
    getOtherGroupMemberIdToLowerName: (s) => {}, getRecentExchangeLowerText: () => '', getMessageCount: () => 0, getIsGroupRealismActive: () => true,
    getGroupAffectionScore: (id, {defaultValue = 0}) =>
        (g[id]?['affectionScore'] as num?)?.toInt() ?? defaultValue,
    getGroupRelationshipTier: (id, {defaultValue = 0}) =>
        (g[id]?['relationshipTier'] as num?)?.toInt() ?? defaultValue,
    setGroupRelationshipTier: (id, v) {}, getGroupLongTermTier: (id, {defaultValue = 0}) =>
        (g[id]?['longTermTier'] as num?)?.toInt() ?? defaultValue,
    setGroupLongTermTier: (id, v) {}, getGroupSpatialStance: (id, {defaultValue = ''}) =>
        (g[id]?['spatialStance'] as String?) ?? defaultValue,
    setGroupSpatialStance: (id, v) {}, getGroupInterCharacterRelationships: (id) =>
        (g[id]?['relationships'] as Map<String, int>?) ?? {},
    setGroupInterCharacterRelationships: (id, m) {}, setGroupAffectionScore: (id, v) {}, getGroupLongTermScore: (id, {defaultValue = 0}) =>
        (g[id]?['longTermScore'] as num?)?.toInt() ?? defaultValue,
    setGroupLongTermScore: (id, v) {}, getGroupTrustLevel: (id, {defaultValue = 0}) =>
        (g[id]?['trustLevel'] as num?)?.toInt() ?? defaultValue,
    setGroupTrustLevel: (id, v) {}, getGroupFixation: (id, {defaultValue = ''}) => defaultValue, setGroupFixation: (id, v) {}, getGroupFixationLifespan: (id, {defaultValue = 0}) => defaultValue,
    setGroupFixationLifespan: (id, v) {},
  );
}

RelationshipInjection createTestRelationship({
  RelationshipService? relSvc, Map<String, Map<String, dynamic>>? groupRealism, bool realism = true, bool isGroupNonObs = false, String speakerId = 'c1', List<CharacterCard>? groupChars,
  CharacterCard? activeChar, bool trackInter = true,
}) {
  final g = groupRealism ?? {};
  final chars = groupChars ?? [];
  final svc =
      relSvc ?? createTestRelSvc(
        groupRealism: g, isGroupNonObs: isGroupNonObs, speakerId: speakerId, chars: chars, trackInter: trackInter,
      );
  return RelationshipInjection(
    relationshipService: svc, getRealismEnabled: () => realism, getIsGroupNonObserverMode: () => isGroupNonObs, getCurrentSpeakerIdForRealism: () => speakerId, getGroupCharacters: () => chars,
    getActiveCharacter: () => activeChar, getShouldTrackInterCharacterRelationships: () => trackInter, getGroupInt: (id, key, {defaultValue = 0}) =>
        (g[id]?[key] as num?)?.toInt() ?? defaultValue,
    getCharacterIdFromCard: (c) => c.name, getInterCharacterRelationships: (id) =>
        (g[id]?['relationships'] as Map<String, int>?) ?? {},
  );
}

EmotionInjection createTestEmotion({
  bool realism = true, String emotion = '', String intensity = 'mild',
}) {
  return EmotionInjection(
    getRealismEnabled: () => realism, getCharacterEmotion: () => emotion, getEmotionIntensity: () => intensity,
  );
}

BehavioralInjection createTestBehavioral({
  RelationshipService? relSvc, bool realism = true,
}) {
  return BehavioralInjection(
    relationshipService: relSvc ?? createTestRelSvc(), getRealismEnabled: () => realism,
  );
}

TimeInjection createTestTime({
  String timeOfDay = 'morning', int dayCount = 1,
  String storyStartDate = '2026-06-30', // a Tuesday — deterministic weekday
}) {
  final time =
      TimeService(
        onNotify: () {}, onSaveChat: () async {}, onSetPendingRealismMetadata: (_, _) {}, onPatchLastMessageRealismState: (_, _, _) {},
      )..seedFromV2OrExt(
        dayCount: dayCount, timeOfDay: timeOfDay, storyStartDate: storyStartDate,
      );
  return TimeInjection(timeService: time);
}

NsfwService createTestNsfwSvc() => NsfwService(
  getGroupInt: (_, _) => 0, getGroupValue: (_, _) => null, setGroupValue: (_, _, _) {},
);

NsfwInjection createTestNsfw({
  NsfwService? nsfwSvc, bool realism = true, CharacterCard? activeChar, bool isGroupNonObs = false, String speakerId = 'c1', List<CharacterCard>? groupChars,
}) {
  return NsfwInjection(
    nsfwService: nsfwSvc ?? createTestNsfwSvc(), getRealismEnabled: () => realism, getActiveCharacter: () => activeChar, getIsGroupNonObserverMode: () => isGroupNonObs,
    getCurrentSpeakerIdForRealism: () => speakerId, getGroupCharacters: () => groupChars ?? [], getCharacterIdFromCard: (c) => c.dbId?.toString() ?? c.name,
  );
}

ChaosInjection createTestChaos({
  ChaosModeService? chaosSvc, CharacterCard? activeChar,
}) {
  final c =
      chaosSvc ?? ChaosModeService(
        onNotify: () {}, onSaveChat: () async {}, onSetPendingRealismMetadata: (_, _) {},
      );
  return ChaosInjection(
    chaosModeService: c, getActiveCharacter: () => activeChar,
  );
}

NeedsSimulation createTestNeedsSim({
  bool realism = true, bool isGroupNonObs = false, String speakerId = '', Map<String, Map<String, int>>? groupNeeds, bool enjoys = false, bool needsEnabled = true,
}) {
  return NeedsSimulation(
    onNotify: () {}, onSaveChat: () async {}, getTimeOfDay: () => 'morning', getRealismEnabled: () => realism, getObserverMode: () => false, getCurrentSpeakerIdForRealism: () => speakerId,
    getIsGroupNonObserverMode: () => isGroupNonObs, getGroupNeeds: (id) => groupNeeds?[id] ?? {}, setGroupNeeds: (_, _) {}, getEnjoysLowHygiene: () => enjoys, getNeedsSimEnabled: () => needsEnabled,
  );
}

NeedsInjection createTestNeeds({
  NeedsSimulation? needsSvc, bool needsEnabled = true, bool realism = true, bool isGroupNonObs = false, String speakerId = 'c1', List<CharacterCard>? groupChars, bool enjoys = false,
  Map<String, Map<String, int>>? groupNeeds,
}) {
  final ne =
      needsSvc ?? createTestNeedsSim(
        realism: realism, isGroupNonObs: isGroupNonObs, speakerId: speakerId, groupNeeds: groupNeeds, enjoys: enjoys, needsEnabled: needsEnabled,
      );
  return NeedsInjection(
    needsSimulation: ne, getNeedsSimEnabled: () => needsEnabled, getRealismEnabled: () => realism, getIsGroupNonObserverMode: () => isGroupNonObs, getCurrentSpeakerIdForRealism: () => speakerId,
    getGroupCharacters: () => groupChars ?? [], getEnjoysLowHygiene: () => enjoys, getGroupNeeds: (id) => groupNeeds?[id] ?? {}, getCharacterIdFromCard: (c) => c.dbId?.toString() ?? c.name,
  );
}

/// A sated vector — every need comfortably high (all steps >= 5).
Map<String, int> satedVector() => {
  for (final k in NeedsSimulation.needKeys) k: 90,
};

// ── Tests ───────────────────────────────────────────────────────────────────

void main() {
  group('fragment builders (words-only)', () {
    // 2026-10-16 (objectives that keep up): the goals block speaks in two
    // voices instead of the depth tiers ("PRIMARY OBJECTIVE", "AUTONOMOUS
    // GOAL", "Current Task"): a goal the user set is story direction, a goal
    // the character chose is what they want. Same fixture; the words changed.
    test(
      'author_note / objective: goals, streaks, stops, stuck steps and resting goals', () {
        final objs = [
          _mkObj('Main quest', depth: 1), {
            ..._mkObj('Side goal', depth: 5, primary: false), 'origin': 'character',
          },
        ];
        final b = createTestAuthorNote(activeObjectives: objs);
        final txt = b.buildObjectiveInjection();
        expect(txt, contains('[Story direction: Main quest. Next:'));
        expect(txt, contains('{{char}} also wants: Side goal.'));
        expect(txt, contains("What they'd do next:"));

        // 2026-10-16 (objectives that keep up): a goal set aside puts nothing in
        // the prompt, and a goal that came with the card is story direction even
        // though the character "has" it.
        final objs2 = <dynamic>[
          {..._mkObj('Open the bakery', depth: 1), 'origin': 'card'}, {
            ..._mkObj('Learn the fiddle', depth: 5, primary: false), 'origin': 'character', 'status': 'dormant',
          }, {
            ..._mkObj('Mend the porch', depth: 5, primary: false), 'origin': 'character', 'tasks': _mkTasks('paint it', completed: ['buy nails']),
          },
        ];
        final txt2 = createTestAuthorNote(
          activeObjectives: objs2,
        ).buildObjectiveInjection();
        expect(
          txt2, contains('[Story direction: Open the bakery. Next: step1.]'),
        );
        expect(txt2, isNot(contains('Learn the fiddle')));
        expect(
          txt2, contains(
            "{{char}} also wants: Mend the porch. Already done: buy nails. "
            "What they'd do next: paint it.",
          ),
        );

        // 2026-10-16 (objectives that keep up part 6): a run of goals that went
        // the same way reaches the model as one line in words, after the goals,
        // and even when no goal is open right now.
        AuthorNoteBuilder note(List<dynamic> goals, String? streak) =>
            AuthorNoteBuilder(
              getActiveObjectives: () => goals, getPrimaryObjective: () => goals.isEmpty ? null : goals.first, tasksForObjective: (_) => _mkTasks('step1'), getSecondaryObjectives: () => const [],
              getStreakLine: () => streak,
            );
        const line = 'Lately, {{char}}\'s plans keep falling through.';
        final withGoal = note([
          {..._mkObj('Open the bakery'), 'origin': 'character'},
        ], line).buildObjectiveInjection();
        expect(
          withGoal.indexOf('[$line]'), greaterThan(withGoal.indexOf('Open the bakery')),
        );
        expect(note(const [], line).buildObjectiveInjection(), '[$line]\n\n');
        expect(note(const [], null).buildObjectiveInjection(), isEmpty);

        // Live run 2026-10-16: steps the task writer ends with a full stop read
        // "...neighborhood.." in the prompt.
        final txt3 = createTestAuthorNote(
          activeObjectives: <dynamic>[
            {
              ..._mkObj('Open the bakery.'), 'origin': 'character', 'tasks': _mkTasks('Bake the bread.', completed: ['Buy flour.']),
            },
          ],
        ).buildObjectiveInjection();
        expect(txt3, isNot(contains('..')));
        expect(
          txt3, contains(
            'Most of all, {{char}} wants: Open the bakery. Already done: Buy '
            "flour. What they'd do next: Bake the bread.]",
          ),
        );

        // Issue #551: a step three goal checks have not moved is no longer named,
        // and a goal the character keeps pushing past the user is left out.
        List<Map<String, dynamic>> tasks(int checks) => [
          {'description': 'buy flour', 'completed': true}, {
            'description': 'bake the bread', 'completed': false, kStuckChecksKey: checks,
          },
        ];
        String build(int checks, {bool resting = false}) => AuthorNoteBuilder(
          getActiveObjectives: () => [_mkObj('Open the bakery')], getPrimaryObjective: () => {
            ..._mkObj('Open the bakery'), 'origin': 'character',
          }, tasksForObjective: (_) => tasks(checks), getSecondaryObjectives: () => const [], isResting: (_) => resting,
        ).buildObjectiveInjection();
        expect(build(kStuckStepChecks - 1), contains('bake the bread'));
        final stuck = build(kStuckStepChecks);
        expect(stuck, contains('Most of all, {{char}} wants: Open the bakery'));
        expect(stuck, isNot(contains('bake the bread')));
        expect(build(0, resting: true), isEmpty);
      },
    );

    test(
      'PARITY: relationship words-only bond, trust, group hostility and inter-character feelings', () {
        final svc = createTestRelSvc();
        svc.loadScalars(
          affectionScore: 250, // tier 9 → deeply attached
          longTermScore: 250, // tier 9 → unbreakable commitment
          trustLevel: 60, // tier 4 → genuinely trusts
        );
        final b = createTestRelationship(
          relSvc: svc, activeChar: CharacterCard(name: 'Alice'),
        );
        final rel = b.buildRelationshipInjection();
        expect(rel, contains('soulmate or life partner'));
        expect(rel, contains('deeply attached'));
        expect(rel, contains('never as generic sweetness')); // voice note
        expect(rel, isNot(contains('points')));
        expect(rel, isNot(contains('Tension is')));
        expect(RegExp(r'\d').hasMatch(rel), isFalse);

        final trust = b.buildTrustBehaviorInjection();
        expect(trust, contains('genuinely trusts'));
        expect(trust, contains('never the baseline temperament')); // tail
        expect(RegExp(r'\d').hasMatch(trust), isFalse);

        final g = {
          'Vex': {
            'relationshipTier': -6, 'longTermTier': -4,
            // 'trust' is the REAL _groupRealism key (not 'trustLevel') — this
            // test guards the production key name.
            'trust': -85, // tier -5 → deeply distrustful
          },
        };
        final b2 = createTestRelationship(
          groupRealism: g, isGroupNonObs: true, speakerId: 'Vex', groupChars: [
            CharacterCard(name: 'Vex'), CharacterCard(name: 'B'),
          ],
        );
        final rel2 = b2.buildRelationshipInjection();
        expect(rel2, contains('Vex is openly antagonistic'));
        expect(rel2, contains('deep-seated resentment'));
        expect(rel2, isNot(contains('neutral to slightly distant')));

        // And the group trust ladder resolves from the group trustLevel.
        final trust2 = b2.buildTrustBehaviorInjection();
        expect(trust2, contains('deeply distrustful'));

        final b3 = createTestRelationship(
          activeChar: CharacterCard(name: 'Alice'),
        ); // all scalars default 0
        expect(b3.buildTrustBehaviorInjection(), isEmpty);
        final rel3 = b3.buildRelationshipInjection();
        expect(rel3, contains('merits of the moment'));
        expect(rel3, contains('developing normally'));

        final g2 = {
          'c1': {
            'relationships': {'Bob': -30, 'Cara': 70, 'Dee': 2},
          },
        };
        final b4 = createTestRelationship(
          groupRealism: g2, isGroupNonObs: true, speakerId: 'c1', groupChars: [
            CharacterCard(name: 'c1'), CharacterCard(name: 'Bob'), CharacterCard(name: 'Cara'), CharacterCard(name: 'Dee'),
          ],
        );
        final txt = b4.buildInterCharacterFeelingsInjection();
        expect(txt, contains('wary and negative toward Bob'));
        expect(txt, contains('deeply fond of and protective toward Cara'));
        expect(txt, isNot(contains('Dee'))); // neutral → silent
        expect(RegExp(r'\d').hasMatch(txt), isFalse); // no (+42) deltas
      },
    );

    test('emotion: mood line; neutral and empty are silent', () {
      expect(
        createTestEmotion(emotion: 'flustered').buildEmotionInjection(), contains('Mood: Flustered, mild'),
      );
      expect(
        createTestEmotion(emotion: 'neutral').buildEmotionInjection(), isEmpty,
      );
      expect(createTestEmotion(emotion: '').buildEmotionInjection(), isEmpty);
    });

    test('time: one line with clock, weekday, and day count', () {
      // Start Tue 2026-06-30; Day 3 = Thu 2026-07-02, evening rep = 6:30 PM.
      final t = createTestTime(timeOfDay: 'evening', dayCount: 3);
      final txt = t.buildTimeInjection();
      expect(
        txt, contains('It is currently 6:30 in the evening on Thursday, July 2nd'),
      );
      expect(txt, contains('(day 3 of the story)'));
    });

    test('nsfw: refractory phase prose, neutral and peak arousal bands', () {
      final n = createTestNsfwSvc();
      n.setNsfwCooldownEnabled(true);
      // 2026-10-06: the refractory counts story minutes (5 judge turns =
      // 75 min, opening turn unspoken); the body line still has no numbers.
      n.setRefractory(Refractory.fromJudgeTurns(5));
      final b = createTestNsfw(
        nsfwSvc: n, activeChar: CharacterCard(name: 'Nia'),
      );
      final txt = b.buildNsfwCooldownInjection();
      expect(txt, contains('just climaxed'));
      expect(txt, isNot(contains('turns')));
      expect(RegExp(r'\d').hasMatch(txt), isFalse);

      final quiet = createTestNsfwSvc();
      quiet.setNsfwCooldownEnabled(true);
      quiet.setArousalLevel(10);
      expect(
        createTestNsfw(
          nsfwSvc: quiet, activeChar: CharacterCard(name: 'A'),
        ).buildNsfwCooldownInjection(), isEmpty,
      );

      final peak = createTestNsfwSvc();
      peak.setNsfwCooldownEnabled(true);
      peak.setArousalLevel(95);
      final txt2 = createTestNsfw(
        nsfwSvc: peak, activeChar: CharacterCard(name: 'Ada'),
      ).buildNsfwCooldownInjection();
      // #770: Lust speaks desire only; the tip-over clause moved to Heat's
      // line (HeatMeter.bodyLine), so peak Lust with no Heat must not carry
      // it. The old assertion pinned the release wording on Lust itself.
      expect(txt2, isNot(contains('tip over')));
      expect(txt2, contains('never produces an orgasm on its own'));
    });

    test(
      'behavioral: fixation + position fragments; trust anchors deleted', () {
        final svc = createTestRelSvc();
        svc.loadScalars(
          affectionScore: 0, longTermScore: 0,
          trustLevel: 90, // would have fired old BLIND TRUST anchor
          activeFixation: 'the promise from 2 nights ago', fixationLifespan: 3, spatialStance: 'sitting on the porch steps',
        );
        final b = createTestBehavioral(relSvc: svc);
        final txt = b.buildBehavioralMechanicsInjection();
        expect(txt, contains('On the mind lately'));
        expect(txt, contains('the promise from 2 nights ago'));
        expect(txt, contains('Position: sitting on the porch steps'));
        expect(txt.toUpperCase(), isNot(contains('BLIND TRUST')));
        expect(txt.toUpperCase(), isNot(contains('MISTRUST')));
      },
    );

    test(
      'buildPositionInjection: at-work, briefs, off-shift and away stances', () {
        // Old copy said "not from the porch" — product name in her world.
        final b = BehavioralInjection(
          relationshipService: createTestRelSvc(), getRealismEnabled: () => true, getOccupation: () => 'clerk', getHours: () => '9-5', getClockMinutes: () => 14 * 60 + 30, getIsGroup: () => false,
        );
        final txt = b.buildPositionInjection();
        expect(txt, contains('At work as a clerk'));
        expect(txt, contains('Write from there.'));
        expect(txt.toLowerCase(), isNot(contains('porch')));
        expect(txt, isNot(contains('Position:')));

        final b2 = BehavioralInjection(
          relationshipService: createTestRelSvc(), getRealismEnabled: () => true, getOccupation: () => 'clerk', getHours: () => '9-5', getOccupationBrief: () => '',
          getClockMinutes: () => 14 * 60 + 30, getIsGroup: () => false,
        );
        expect(
          b2.buildPositionInjection(), 'At work as a clerk. Write from there.',
        );

        const brief = 'Keeps the diner grill and the late-night register';
        final b3 = BehavioralInjection(
          relationshipService: createTestRelSvc(), getRealismEnabled: () => true, getOccupation: () => 'clerk', getHours: () => '9-5', getOccupationBrief: () => brief,
          getClockMinutes: () => 14 * 60 + 30, getIsGroup: () => false,
        );
        final txt2 = b3.buildPositionInjection();
        expect(txt2, contains('At work as a clerk.'));
        expect(txt2, contains(brief));
        expect(txt2, contains('Write from there.'));
        expect(txt2, isNot(contains('as a clerk $brief')));
        expect(txt2, isNot(contains('as a $brief')));

        const brief2 = 'Keeps the diner grill and the late-night register';
        final b4 = BehavioralInjection(
          relationshipService: createTestRelSvc(), getRealismEnabled: () => true, getOccupation: () => 'clerk', getHours: () => '9-5', getOccupationBrief: () => brief2, getClockMinutes: () => 20 * 60,
          getIsGroup: () => false,
        );
        final txt3 = b4.buildPositionInjection();
        expect(txt3, contains('Works as a clerk.'));
        expect(txt3, contains(brief2));
        expect(txt3, isNot(contains('At work')));
        expect(txt3, isNot(contains('Write from there.')));

        final svc = createTestRelSvc();
        svc.loadScalars(
          affectionScore: 0, longTermScore: 0, trustLevel: 0, spatialStance: 'She left the kitchen',
        );
        final b5 = BehavioralInjection(
          relationshipService: svc, getRealismEnabled: () => true, getIsGroup: () => false,
        );
        final txt4 = b5.buildPositionInjection();
        expect(txt4, contains('Away from {{user}}'));
        expect(txt4, contains('left the kitchen'));
        expect(txt4, contains('Write from there.'));
        expect(txt4.toLowerCase(), isNot(contains('porch')));

        final svc2 = createTestRelSvc();
        svc2.loadScalars(
          affectionScore: 0, longTermScore: 0, trustLevel: 0, spatialStance: 'She left the kitchen',
        );
        final b6 = BehavioralInjection(
          relationshipService: svc2, getRealismEnabled: () => true, getIsGroup: () => true,
        );
        expect(
          b6.buildPositionInjection(), contains('Position: She left the kitchen'),
        );
        expect(b6.buildPositionInjection(), isNot(contains('Away from')));
      },
    );

    test('chaos: calm house register — no ALL-CAPS wall, event intact', () {
      final c = ChaosModeService(
        onNotify: () {}, onSaveChat: () async {}, onSetPendingRealismMetadata: (_, _) {},
      );
      c.setPendingChaosInjection('A bird lands on the windowsill.');
      final b = createTestChaos(
        chaosSvc: c, activeChar: CharacterCard(name: 'C'),
      );
      final txt = b.buildChanceTimeInjection();
      expect(txt, contains('SCENE EVENT — CANON'));
      expect(txt, contains('A bird lands'));
      expect(txt, isNot(contains('MANDATORY')));
      expect(txt, isNot(contains('React NOW')));
      expect(txt, contains('Never mention "Chance Time"'));
      expect(c.chaosEventDelivered, isTrue);
    });
  });

  group('needs fragments (salience + parity)', () {
    test(
      'needs: PARITY per-member hygiene, salience bands, worst-3 cap and the disabled gate', () {
        final gneeds = {'g1': satedVector()};
        final b = createTestNeeds(
          isGroupNonObs: true, speakerId: 'g1', groupChars: [CharacterCard(name: 'G1')], groupNeeds: gneeds,
        );
        expect(b.buildNeedsInjection(), isEmpty);

        // Needs v2 (2026-10-06): every need injects from the mild band (41-55)
        // with a line that says it is not pressing; above 55 nothing is said.
        // Hunger and bladder no longer wait a band longer than the others.
        final mild = createTestNeeds(
          isGroupNonObs: true, speakerId: 'g1', groupChars: [CharacterCard(name: 'G1')], groupNeeds: {
            'g1': {...satedVector(), 'hunger': 54, 'bladder': 50},
          },
        );
        final mildTxt = mild.buildNeedsInjection();
        expect(mildTxt, contains('Hunger: Could eat.'));
        expect(
          mildTxt, contains('Bladder: Could use a bathroom at some point.'),
        );

        final quiet = createTestNeeds(
          isGroupNonObs: true, speakerId: 'g1', groupChars: [CharacterCard(name: 'G1')], groupNeeds: {
            'g1': {...satedVector(), 'hunger': 56, 'bladder': 60},
          },
        );
        expect(quiet.buildNeedsInjection(), isEmpty);

        final biting = createTestNeeds(
          isGroupNonObs: true, speakerId: 'g1', groupChars: [CharacterCard(name: 'G1')], groupNeeds: {
            'g1': {...satedVector(), 'hunger': 40},
          },
        );
        final txt = biting.buildNeedsInjection();
        expect(txt, contains('Hunger: Getting hungry'));
        expect(txt, isNot(contains('Could eat.')));

        final gneeds2 = {
          'g1': {
            ...satedVector(), 'hunger': 10, 'energy': 20, 'fun': 30, 'comfort': 35,
          },
        };
        final b2 = createTestNeeds(
          isGroupNonObs: true, speakerId: 'g1', groupChars: [CharacterCard(name: 'G1')], groupNeeds: gneeds2,
        );
        final lines = b2
            .buildNeedsInjection() .split('\n') .where((l) => l.isNotEmpty) .toList();
        expect(lines.length, 3); // cap
        expect(lines.first, startsWith('Hunger:')); // worst first
        expect(RegExp(r'\d').hasMatch(lines.join()), isFalse);

        final seraphine = CharacterCard(
          name: 'Seraphine', frontPorchExtensions: FrontPorchExtensions(enjoysLowHygiene: false),
        );
        final iris = CharacterCard(
          name: 'Iris', frontPorchExtensions: FrontPorchExtensions(enjoysLowHygiene: true),
        );
        final gneeds3 = {
          'Seraphine': {...satedVector(), 'hygiene': 88, 'hunger': 54},
        };
        final b3 = createTestNeeds(
          isGroupNonObs: true, speakerId: 'Seraphine', groupChars: [seraphine, iris], groupNeeds: gneeds3,
          enjoys: true, // the LEAKED global (Iris) — must be ignored
        );
        final txt2 = b3.buildNeedsInjection();
        // Seraphine's 88 hygiene is sated for HER — with the words-only
        // salience gate that means NO hygiene line at all (and certainly not
        // the inverted too-clean distress text).
        expect(txt2, isNot(contains('Hygiene:')));
        expect(txt2.toLowerCase(), isNot(contains('scrubbed')));
        expect(txt2.toLowerCase(), isNot(contains('filthy')));

        final jenny = CharacterCard(
          name: 'Jenny', frontPorchExtensions: FrontPorchExtensions(enjoysLowHygiene: true),
        );
        final gneeds4 = {
          'Jenny': {...satedVector(), 'hygiene': 95},
        };
        final b4 = createTestNeeds(
          isGroupNonObs: true, speakerId: 'Jenny', groupChars: [jenny], groupNeeds: gneeds4,
          enjoys: false, // her OWN card flag is what matters, not the global
        );
        final txt3 = b4.buildNeedsInjection();
        // 95 inverts to a distressed step for her → the too-clean text shows
        // (a raw-value sort would have ranked 95 as her LEAST urgent need).
        expect(txt3, contains('Hygiene:'));
        expect(
          txt3.toLowerCase(), anyOf(contains('scrubbed'), contains('too')),
        );
        expect(txt3.toLowerCase(), isNot(contains('filthy')));
        expect(RegExp(r'\d').hasMatch(txt3), isFalse);

        expect(
          createTestNeeds(needsEnabled: false).buildNeedsInjection(), isEmpty,
        );
      },
    );
  });

  group('RealismStateInjection composer', () {
    RealismStateInjection createComposer({
      required RelationshipService relSvc, required NsfwService nsfwSvc, required NeedsSimulation needsSim, String emotion = '', String timeOfDay = 'evening', int dayCount = 3, bool realism = true,
      CharacterCard? activeChar,
    }) {
      final active = activeChar ?? CharacterCard(name: 'Alice');
      return RealismStateInjection(
        relationshipInjection: createTestRelationship(
          relSvc: relSvc, activeChar: active,
        ), emotionInjection: createTestEmotion(
          emotion: emotion, intensity: 'moderate',
        ), timeInjection: createTestTime(timeOfDay: timeOfDay, dayCount: dayCount),
        // Weather off in composer tests — the fragment contributes '' and the
        // block shape stays identical to pre-weather expectations. The
        // weather-on path is covered in weather_engine_test.dart.
        weatherInjection: WeatherInjection(
          getWeather: () => null, getPreviousSegment: () => null, getUpcoming: () => null,
        ),
        // Ambitions off in composer tests — active char has none, so the
        // fragment contributes '' (weather-off precedent). Ambition-on paths
        // are covered in ambition_service_test.dart.
        ambitionInjection: AmbitionInjection(
          ambitionService: AmbitionService(
            journalStore: JournalStore(getDb: () => null), growthStore: GrowthStore(getDb: () => null), fireEval: (_) async => null, getMaxCards: () => 30,
          ), getSessionId: () => null, getActiveCharacter: () => active, getIsGroupNonObserverMode: () => false, getCurrentSpeakerIdForRealism: () => '', getGroupCharacters: () => const [],
          getCharacterIdFromCard: (c) => c.name,
        ),
        // Preferences off in composer tests — the active char carries no
        // likes/dislikes, so the fragment contributes '' and the block shape
        // stays identical (weather/ambition precedent). Preference-on paths
        // live in preferences_injection_test.dart.
        preferencesInjection: PreferencesInjection(
          getActiveCharacter: () => active, getIsGroupNonObserverMode: () => false, getCurrentSpeakerIdForRealism: () => '', getGroupCharacters: () => const [], getCharacterIdFromCard: (c) => c.name,
          getNsfwEnabled: () => false,
        ),
        // Pockets off in composer tests — no record for the active char, so
        // the fragment contributes '' and the block shape is unchanged
        // (weather/ambition/preferences precedent). Pockets-on paths live in
        // inventory_injection_test.dart.
        inventoryInjection: InventoryInjection(
          getActiveCharacter: () => active, getIsGroupNonObserverMode: () => false, getCurrentSpeakerIdForRealism: () => '', getGroupCharacters: () => const [], getCharacterIdFromCard: (c) => c.name,
          getCurrentDay: () => 0, getPockets: (_) => null,
        ),
        // Promises off in composer tests — null session → '' (ambition/weather
        // precedent). Promise-on paths live in promise_debt_service_test.dart.
        promiseDebtInjection: PromiseDebtInjection(
          promiseDebtService: PromiseDebtService(
            journalStore: JournalStore(getDb: () => null), fireEval: (_) async => null, getMaxCards: () => 30, applyTrustDelta: (_) {}, applyBondDelta: (_) {},
          ), getSessionId: () => null, getActiveCharacter: () => active, getIsGroupNonObserverMode: () => false, getCurrentSpeakerIdForRealism: () => '', getGroupCharacters: () => const [],
          getCharacterIdFromCard: (c) => c.name, getUserName: () => 'Ben',
        ), behavioralInjection: createTestBehavioral(relSvc: relSvc), nsfwInjection: createTestNsfw(nsfwSvc: nsfwSvc, activeChar: active), needsInjection: createTestNeeds(needsSvc: needsSim),
        getRealismEnabled: () => realism, getIsGroupNonObserverMode: () => false, getCurrentSpeakerIdForRealism: () => '', getGroupCharacters: () => const [], getActiveCharacter: () => active,
        getCharacterIdFromCard: (c) => c.name,
      );
    }

    test('INVARIANT: busy block carries no simulation scalars — the only '
        'digit is the day count', () {
      final relSvc = createTestRelSvc();
      relSvc.loadScalars(
        affectionScore: 120, longTermScore: 90, trustLevel: 55, activeFixation: 'the promise Ben made last night', fixationLifespan: 3, spatialStance: 'sitting beside Ben on the porch steps',
      );
      final nsfwSvc = createTestNsfwSvc();
      nsfwSvc.setNsfwCooldownEnabled(true);
      nsfwSvc.setArousalLevel(30);
      final needsSim = createTestNeedsSim();
      needsSim.initializeFresh();
      needsSim.applySceneImpact(
        NeedsImpact(deltas: {'hunger': -60, 'energy': -45}),
      );

      final composer = createComposer(
        relSvc: relSvc, nsfwSvc: nsfwSvc, needsSim: needsSim, emotion: 'happy',
      );
      final block = composer.buildRealismStateInjection();

      expect(block, startsWith('[How Alice is right now:'));
      expect(block, contains('never quote meters'));
      expect(block, contains('Mood: Happy'));
      expect(block, contains('Hunger:'));
      expect(block, contains('Position:'));

      // The scalar invariant. Free-text fields are masked (they may carry
      // legitimate digits); the scene-time sentence is the one allowed digit
      // carrier (clock digits and dates are normal fiction, unlike meters —
      //.
      var masked = block
          .replaceAll(
            RegExp(r'It is currently .+ \(day \d+ of the story\)\.'), '<scene-time>',
          ) .replaceAll('the promise Ben made last night', '<fixation>') .replaceAll('sitting beside Ben on the porch steps', '<stance>');
      expect(
        RegExp(r'\d').hasMatch(masked), isFalse, reason: 'simulation scalars must never reach the generation prompt',
      );
      expect(block, isNot(contains('/100')));
      expect(block, isNot(contains('points')));
      expect(block, isNot(contains('turns remaining')));
    });

    test('composer: quiet turn, realism off, and the macro-resolve contract', () {
      final needsSim = createTestNeedsSim();
      needsSim.initializeFreshWithDefaults(satedVector());
      final composer = createComposer(
        relSvc: createTestRelSvc(), // all zeros
        nsfwSvc: createTestNsfwSvc(), // cooldown disabled
        needsSim: needsSim, emotion: 'neutral', timeOfDay: 'late_morning', dayCount: 1,
      );
      final block = composer.buildRealismStateInjection();
      // Start Tue 2026-06-30, Day 1, late-morning rep 11:30.
      expect(block, contains('It is currently 11:30 in the late morning'));
      expect(block, contains('merits of the moment'));
      expect(block, isNot(contains('Mood:')));
      expect(block, isNot(contains('Hunger:')));
      expect(block, isNot(contains('Body:')));
      // Neutral tiers carry no warmth to mis-express — the voice note gates off.
      expect(block, isNot(contains('generic sweetness')));
      // Well under the ~300 token ceiling — a quiet turn stays quiet.
      // (~130 est. tokens: header + time + bond/trust-0 fold + guard.)
      // "currently" added ~3 tokens to the time line (2026-08-18).
      expect(block.length / 4, lessThan(160));

      final composer2 = createComposer(
        relSvc: createTestRelSvc(), nsfwSvc: createTestNsfwSvc(), needsSim: createTestNeedsSim(), realism: false,
      );
      expect(composer2.buildRealismStateInjection(), isEmpty);

      final relSvc = createTestRelSvc();
      relSvc.loadScalars(
        affectionScore: 120, longTermScore: 90, trustLevel: 55,
      );
      final composer3 = createComposer(
        relSvc: relSvc, nsfwSvc: createTestNsfwSvc(), needsSim: createTestNeedsSim()..initializeFresh(),
      );
      // The composer's output is macro-resolved by chat_service_generation —
      // {{user}} present here proves the builders stayed name-agnostic.
      expect(composer3.buildRealismStateInjection(), contains('{{user}}'));
    });
  });

  group('mood with bite (docs/design/mood-with-bite.md)', () {
    EmotionInjection mood({
      String emotion = 'furious', String intensity = 'strong', String cause = 'he lied about the money', int held = 0,
    }) => EmotionInjection(
      getRealismEnabled: () => true, getCharacterEmotion: () => emotion, getEmotionIntensity: () => intensity, getEmotionCause: () => cause, getEmotionHeldTurns: () => held,
    );

    test('the mood line: intensity, cause, hold and effects', () {
      expect(
        mood(intensity: 'mild').buildEmotionInjection(), startsWith(
          'Mood: Furious, mild, since he lied about the money — it ' 'colours tone',
        ),
      );
      expect(
        mood(intensity: 'moderate').buildEmotionInjection(), contains(
          'Mood: Furious, moderate, because he lied about the money — ' 'it shapes what they say and do this turn.',
        ),
      );
      expect(
        mood().buildEmotionInjection(), contains(
          'Mood: Furious, strong, because he lied about the money — it ' 'leads this reply: they act on it before anything else.',
        ),
      );

      expect(mood(held: 1).buildEmotionInjection(), isNot(contains('still')));
      expect(mood(held: 3).buildEmotionInjection(), contains(', still —'));
      expect(
        mood(held: 7).buildEmotionInjection(), contains(', for a while now —'),
      );
      expect(
        RegExp(r'\d').hasMatch(mood(held: 7).buildEmotionInjection()), isFalse,
      );

      final strong = mood().buildEmotionInjection();
      expect(strong, contains('\nIn their own way: the grievance comes first'));
      expect(strong, contains('may refuse, argue, withdraw or leave'));
      expect(
        mood(intensity: 'moderate').buildEmotionInjection(), contains('\nIn their own way: less patience'),
      );
      expect(
        mood(intensity: 'mild').buildEmotionInjection(), isNot(contains('In their own way')),
      );
      expect(
        mood(emotion: 'undone').buildEmotionInjection(), isNot(contains('In their own way')), reason: 'a word the family map does not know gets no pull',
      );
    });

    test('never an instruction to comply', () {
      for (final tone in MoodTone.values) {
        final (moderate, strong) = kMoodEffectsCopy[tone]!;
        for (final copy in [moderate, strong]) {
          expect(copy, isNot(contains('must')));
          expect(copy, isNot(contains('compl')));
          expect(copy, isNot(contains('obey')));
        }
      }
    });

    test('one fragment, no cause, and neutral silence', () {
      final text = mood().buildEmotionInjection();
      expect('\n'.allMatches(text).length, 1);
      expect(text, isNot(contains('\n\n')));

      expect(
        mood(cause: '', intensity: 'mild').buildEmotionInjection(), 'Mood: Furious, mild — it colours tone and word choice.',
      );
      expect(mood(emotion: 'neutral').buildEmotionInjection(), isEmpty);
      expect(mood(emotion: '').buildEmotionInjection(), isEmpty);
    });
  });

  // Recovery overhaul PR 3: the soft ladder. Hard rungs ship unchanged; a
  // soft body gets glow → tender → warm-again (decision 6, copy pinned to
  // the mockup), and the pronoun-free contract holds for EVERY rung — whole
  // words, case-insensitive, because a bare she|he|her|his matches inside
  // "the", "other" and "there" and would fail on the shipped ladder.
  group('soft-gate ladder (PR 3)', () {
    NsfwService softSvc(Refractory r, {int? arousal}) {
      final n = createTestNsfwSvc();
      n.setNsfwCooldownEnabled(true);
      n.setRefractory(r);
      if (arousal != null) n.setArousalLevel(arousal);
      return n;
    }

    String text(Refractory r, {int? arousal}) => createTestNsfw(
      nsfwSvc: softSvc(r, arousal: arousal), activeChar: CharacterCard(name: 'Nia'),
    ).buildNsfwCooldownInjection();

    test('the soft ladder rungs: glow, tender, warm-again and a hard body', () {
      final t = text(Refractory.tenderness([0]));
      expect(t, contains('just climaxed — trembling and flushed'));
      expect(t, contains('oversensitive in the best way'));
      expect(t, contains('a flinch that turns into pulling closer'));
      expect(t, isNot(contains('cannot respond yet')));

      final t2 = text(
        const Refractory(
          minutes: 10, total: 15, opened: true, soft: true, peaks: [10, 0],
        ),
      );
      expect(t2, contains('still humming from it'));
      expect(t2, contains('a flinch that turns into leaning in'));
      expect(t2, contains('lands at half weight'));
      expect(t2, isNot(contains('cannot respond yet')));
      expect(t2, isNot(contains('"not yet"')));

      // Window gone, a peak still counted: this beat outranks even the
      // "heavily aroused" rung, so cuddle time does not snap to chasing.
      final t3 = text(const Refractory(soft: true, peaks: [30]), arousal: 55);
      expect(t3, contains('is warm again'));
      expect(t3, contains('nothing is being chased yet'));
      // #770: the "heavily aroused" rung's marker is now "vocal and wanting
      // more" ("chasing release" was release wording on Lust).
      expect(t3, isNot(contains('vocal and wanting more')));
      // Past the hour the normal ladder returns.
      expect(
        text(const Refractory(soft: true), arousal: 55), contains('vocal and wanting more'),
      );

      // Mid-window soft→hard flip (path-complete §5): the body still
      // carries peak stamps, but every reader branches on the mode — the
      // soft warmth words belong to a soft body only.
      final t4 = text(const Refractory(peaks: [10]), arousal: 55);
      expect(t4, isNot(contains('is warm again')));
      expect(t4, contains('vocal and wanting more')); // #770 marker
    });

    test('no rung of any ladder speaks a gendered pronoun', () {
      final genders = RegExp(
        r'\b(she|her|hers|herself|he|him|his|himself)\b', caseSensitive: false,
      );
      final ladders = [
        text(Refractory.fromJudgeTurns(5)), // hard opening
        text(const Refractory(minutes: 50, total: 60, opened: true)), // deep
        text(const Refractory(minutes: 10, total: 60, opened: true)), // late
        text(Refractory.none, arousal: -70), text(Refractory.none, arousal: -30), text(Refractory.none, arousal: 20), text(Refractory.none, arousal: 55), text(Refractory.none, arousal: 75),
        text(Refractory.none, arousal: 95),
        text(Refractory.tenderness([0])), // glow
        text(
          const Refractory(
            minutes: 10, total: 15, opened: true, soft: true, peaks: [10, 0],
          ),
        ), // tender
        text(const Refractory(soft: true, peaks: [30])), // warm-again
      ];
      for (final t in ladders) {
        expect(t, isNotEmpty);
        expect(
          genders.hasMatch(t), isFalse, reason:
              'the ladder interpolates \$name and speaks of the body — ' 'never a gendered pronoun: $t',
        );
      }
    });

    test('the eval refractory note branches on mode — and stops lying about '
        '"just climaxed" late in a lock', () {
      final hard = RealismPromptFragments.arousalSection(
        'Nia', 'You', 0, 44, true,
      );
      expect(
        hard, contains(
          'is in the post-orgasm refractory (about 45 min ' 'left)',
        ),
      );
      expect(hard, contains('(-3 to +5)'));
      expect(
        hard, isNot(contains('just climaxed')), reason:
            'the note rides every turn of a three-hour lock; "just" ' 'read wrong after the first reply',
      );
      final soft = RealismPromptFragments.arousalSection(
        'Nia', 'You', 70, 12, true, refractorySoft: true,
      );
      expect(soft, contains('oversensitive after climax'));
      expect(soft, contains('desire stays up'));
      expect(soft, contains('tenderness, not rejection'));
      expect(
        soft, contains('(-3 to +5)'), reason:
            'both modes keep the ' 'gentle band',
      );
      expect(soft, isNot(contains('low desire')));
      expect(
        RealismPromptFragments.arousalSection('Nia', 'You', 30, 0, true), isNot(contains('NOTE')),
      );
    });
  });

  group('warmth tail (PR 4)', () {
    NsfwService tailSvc({required Refractory r, int? arousal}) {
      final n = createTestNsfwSvc();
      n.setNsfwCooldownEnabled(true);
      n.setRefractory(r);
      if (arousal != null) n.setArousalLevel(arousal);
      return n;
    }

    String tailText(Refractory r, {int? arousal}) => createTestNsfw(
      nsfwSvc: tailSvc(r: r, arousal: arousal), activeChar: CharacterCard(name: 'Nia'),
    ).buildNsfwCooldownInjection();

    const cleared = Refractory(tail: Refractory(minutes: 45, total: 45));

    test(
      'the tail rung: neutral silence, strong desire, a soured body, no pronoun', () {
        final t = tailText(cleared, arousal: 10);
        expect(t, contains('still riding a warm afterglow'));
        expect(t, contains('small kindnesses land harder'));
        expect(t, contains('any desire that has come back cools slowly'));
        expect(t, isNot(contains('vocal and wanting more'))); // #770 marker
        // The same body with no tail says nothing at 10 — the tail rung is
        // the only difference.
        expect(
          tailText(Refractory.none, arousal: 10), isEmpty, reason: 'without the seeded warmth the ladder stays silent',
        );

        expect(
          tailText(cleared, arousal: 55),
          contains('vocal and wanting more'), // #770 marker
          reason: 'a body that is genuinely hungry again speaks the real rung',
        );
        expect(
          tailText(cleared, arousal: -30), contains('physically closed-off'), reason: 'the tail never overrules aversion',
        );
        expect(
          tailText(
            const Refractory(
              minutes: 30, total: 60, opened: true, tail: Refractory(minutes: 45, total: 45),
            ), arousal: 10,
          ), isNot(contains('still riding a warm afterglow')), reason: 'the lock rung speaks while the lock runs — tail is frozen',
        );

        final t2 = tailText(cleared, arousal: 0);
        expect(t2, contains('still riding a warm afterglow'));
        final genders = RegExp(
          r'\b(she|her|hers|herself|he|him|his|himself)\b', caseSensitive: false,
        );
        final rungs = [
          tailText(cleared, arousal: -5), tailText(cleared, arousal: 5), tailText(cleared, arousal: 20), tailText(cleared, arousal: 35), for (final a in [-80, -40, 10, 30, 55, 80, 100])
            tailText(
              const Refractory(
                minutes: 40, total: 60, opened: true, tail: Refractory(minutes: 20, total: 20),
              ), arousal: a,
            ),
        ];
        for (final rung in rungs) {
          expect(genders.hasMatch(rung), isFalse, reason: 'sloppy: $rung');
        }
      },
    );

    test('the eval note holds arousal through the tail instead of cooling', () {
      final tailed = RealismPromptFragments.arousalSection(
        'Nia', 'You', 20, 0, true, warmthTailMinutes: 40,
      );
      expect(tailed, contains('still riding a warm afterglow after climax'));
      expect(tailed, contains('HOLD arousal where it is (return 0)'));
      expect(
        tailed, isNot(contains('post-orgasm refractory')), reason: 'the lock note belongs to the lock, the tail note to the tail',
      );
      final plain = RealismPromptFragments.arousalSection(
        'Nia', 'You', 20, 0, true,
      );
      expect(
        plain, isNot(contains('still riding a warm afterglow')), reason: 'no tail, no note',
      );
    });
  });

  // Recovery overhaul PR 5: the mutual opening. One variant per mode,
  // replacing the partner-facing clause only while the beat's climax
  // verdict stamped {{user}} came too — everywhere else today's copy
  // ships verbatim, and the pronoun-free contract still holds.
  group('mutual opening (PR 5)', () {
    String mutualText(
      Refractory r, {
      required bool mutual, String name = 'Nia',
    }) {
      final n = createTestNsfwSvc();
      n.setNsfwCooldownEnabled(true);
      n.setRefractory(r);
      return NsfwInjection(
        nsfwService: n, getRealismEnabled: () => true, getActiveCharacter: () => CharacterCard(name: name), getIsGroupNonObserverMode: () => false, getCurrentSpeakerIdForRealism: () => 'c1',
        getGroupCharacters: () => const [], getCharacterIdFromCard: (c) => c.dbId?.toString() ?? c.name, getMutualOpening: () => mutual,
      ).buildNsfwCooldownInjection();
    }

    test('mutual opening rungs: hard, soft, unstamped and mid-window', () {
      final t = mutualText(Refractory.fromJudgeTurns(6), mutual: true);
      expect(t, contains('just climaxed — still trembling, flushed'));
      expect(t, contains('came undone together'));
      expect(t, contains('neither willing to move first'));
      expect(t, isNot(contains('If {{user}} starts something sexual again')));
      expect(
        t, contains('cannot be answered'), reason: 'the hard lock stays true even when it is shared',
      );

      expect(
        mutualText(Refractory.fromJudgeTurns(6), mutual: false), contains('If {{user}} starts something sexual again'),
      );

      final t2 = mutualText(Refractory.tenderness([0]), mutual: true);
      expect(t2, contains('oversensitive in the best way'));
      expect(t2, contains('came undone together'));
      expect(t2, contains('the wind-down is shared'));
      expect(t2, isNot(contains('a flinch that turns into pulling closer')));

      expect(
        mutualText(Refractory.tenderness([0]), mutual: false), contains('a flinch that turns into pulling closer'),
      );

      // The stamp is opening-turn-only: past the first reply the normal
      // tender rung ships even if the closure wrongly says mutual.
      final t3 = mutualText(
        const Refractory(
          minutes: 10, total: 15, opened: true, soft: true, peaks: [10, 0],
        ), mutual: true,
      );
      expect(t3, contains('still humming from it'));
      expect(t3, isNot(contains('came undone together')));
    });

    test('the mutual rungs speak no gendered pronoun', () {
      final genders = RegExp(
        r'\b(she|her|hers|herself|he|him|his|himself)\b', caseSensitive: false,
      );
      for (final t in [
        mutualText(Refractory.fromJudgeTurns(6), mutual: true), mutualText(Refractory.tenderness([0]), mutual: true),
      ]) {
        expect(
          t, isNot(contains(genders)), reason:
              'the mutual rungs interpolate \$name and speak of the ' 'body — never a gendered pronoun: $t',
        );
      }
    });

    test('the mutual flag reaches the note and the prompt-builder chain', () {
      final mutual = RealismPromptFragments.arousalSection(
        'Nia', 'You', 30, 45, true, mutualOpening: true,
      );
      expect(mutual, contains('came undone together'));
      expect(mutual, contains('shared recovery, not distance'));
      expect(
        mutual, contains('(-3 to +5)'), reason:
            'the sentence colors how low desire reads — the band is ' 'the same law',
      );
      final plain = RealismPromptFragments.arousalSection(
        'Nia', 'You', 30, 45, true,
      );
      expect(plain, isNot(contains('came undone together')));
      final softMutual = RealismPromptFragments.arousalSection(
        'Nia', 'You', 30, 45, true, refractorySoft: true, mutualOpening: true,
      );
      expect(softMutual, contains('came undone together'));
      expect(softMutual, contains('oversensitive after climax'));

      // The eval call sites reach the fragment through the builder —
      // silently dropping the param mid-chain must fail something.
      final p = RealismPromptBuilder.emotionalEvalPrompt(
        charName: 'Nia', userName: 'You', dossier: '', standing: '', recent: '', arousalEnabled: true, arousalLevel: 30, refractoryMinutesLeft: 45, mutualOpening: true,
      );
      expect(p, contains('came undone together'));
    });
  });

  // Recovery overhaul PR 7: the bonding surge is ONE conditional clause
  // speaking through every afterglow window (hard note, soft note, tail
  // note, bond section) — conditioned on wanted intimacy plus warmth, with
  // the duty clause (the dissociation pin) every time.
  group('the bond surge is one conditional (PR 7)', () {
    const duty =
        'if it was duty, transaction, or skill on autopilot, the body ' 'cools on schedule and the heart may not follow — a flat or ' 'dipped bond is the honest score there';

    String hardNote() => RealismPromptFragments.arousalSection(
      'Nia', 'You', 30, 45, true, bondScoredHere: true,
    );
    String softNote() => RealismPromptFragments.arousalSection(
      'Nia', 'You', 30, 45, true, refractorySoft: true, bondScoredHere: true,
    );
    String tailNote() => RealismPromptFragments.arousalSection(
      'Nia', 'You', 20, 0, true, warmthTailMinutes: 40, bondScoredHere: true,
    );
    String bond() => RealismPromptFragments.bondSection('Nia', 'You');

    test('every window speaks the conditional', () {
      for (final (name, text) in [
        ('hard refractory note', hardNote()), ('soft refractory note', softNote()), ('warmth tail note', tailNote()), ('bond section', bond()),
      ]) {
        expect(
          text, contains(
            'If the climax was wanted and Nia holds real warmth toward ' 'You, affectionate contact during the afterglow counts more ' 'toward short-term bond',
          ), reason: '$name lost the surge — the copy drifted',
        );
        expect(
          text, contains(duty), reason:
              '$name lost the duty clause — the dissociation archetype ' 'must have a legal "the heart did not follow" reading',
        );
        expect(
          text, isNot(contains('{{user}}')), reason: 'judge lanes resolve no macros — $name leaks the token',
        );
        // Notes join the clause after a single space; the bond rubric
        // indents it two like its siblings. The artifact is one extra
        // space MORE than that (clause keeps no leading space itself).
        expect(
          text, isNot(
            contains(
              name == 'bond section' ? '   If the climax' : '  If the climax',
            ),
          ), reason: '$name double-spaces before the clause',
        );
      }
    });

    test('one copy: all four emit the identical sentence', () {
      // The drift pin, structural: extract the clause each surface
      // actually emitted and require byte equality. A paraphrase in any
      // one window fails here even if a loose contains() would pass.
      String? extracted;
      for (final (name, text) in [
        ('hard', hardNote()), ('soft', softNote()), ('tail', tailNote()), ('bond', bond()),
      ]) {
        final start = text.indexOf('If the climax was wanted');
        expect(start, greaterThan(-1), reason: '$name lacks the clause');
        final end = text.indexOf('.', start + duty.length) + 1;
        final clause = text.substring(start, end);
        extracted ??= clause;
        expect(clause, extracted, reason: '$name paraphrased the surge');
      }
    });

    test(
      'where the surge clause does not ride: bare path, emotional judge, fused prompt', () {
        // The clause rides afterglow surfaces, not every arousal line: a
        // plain turn with no refractory and no tail must not read about
        // someone else's afterglow. (The bond section keeps it always —
        // it is conditional prose, inert outside a scene.)
        final bare = RealismPromptFragments.arousalSection(
          'Nia', 'You', 10, 0, true,
        );
        expect(bare, isNot(contains('the climax was wanted')));

        // The multi-call lane serves every local backend, and its emotional
        // judge scores emotion + arousal_delta only — bond advice on that
        // prompt has no field, and small models pour it into the number
        // that IS there. The notes carry the clause only when the same
        // prompt scores bond; the trio's advice rides bondSection instead.
        final emotional = RealismPromptBuilder.emotionalEvalPrompt(
          charName: 'Nia', userName: 'You', dossier: '', standing: '', recent: '', arousalEnabled: true, arousalLevel: 30, refractoryMinutesLeft: 45,
        );
        expect(emotional, isNot(contains('the climax was wanted')));
        expect(emotional, contains('post-orgasm refractory'));
        final relationship = RealismPromptFragments.bondSection('Nia', 'You');
        expect(
          relationship, contains('the climax was wanted'), reason: 'the trio must still get the surge where the field lives',
        );

        final fused = RealismPromptBuilder.oneShotEvalPrompt(
          charName: 'Nia', userName: 'You', dossier: '', standing: '', recent: '', arousalEnabled: true, arousalLevel: 30, refractoryMinutesLeft: 45,
        );
        expect(
          RegExp('the climax was wanted').allMatches(fused).length, 2, reason:
              'bond section line + the refractory note, one copy each ' '(double-emphasis is accepted cost, path-complete §2)',
        );
        expect(fused, contains(duty));
      },
    );
  });

  // Recovery overhaul PR 8: the grey drift. Opt-in per card, stamped at
  // the first reading, and every surface it touches keeps the old copy
  // verbatim when the window is closed.
  group('grey-drift opening (PR 8)', () {
    String pcdText(
      Refractory r, {
      required bool pcd, bool mutual = false, String name = 'Nia',
    }) {
      final n = createTestNsfwSvc();
      n.setNsfwCooldownEnabled(true);
      n.setRefractory(r);
      return NsfwInjection(
        nsfwService: n, getRealismEnabled: () => true, getActiveCharacter: () => CharacterCard(name: name), getIsGroupNonObserverMode: () => false, getCurrentSpeakerIdForRealism: () => 'c1',
        getGroupCharacters: () => const [], getCharacterIdFromCard: (c) => c.dbId?.toString() ?? c.name, getMutualOpening: () => mutual, getPcdActive: () => pcd,
      ).buildNsfwCooldownInjection();
    }

    test(
      'grey-drift rungs: hard, soft, outranking mutual, closed and mid-window', () {
        final t = pcdText(Refractory.fromJudgeTurns(6), pcd: true);
        expect(t, contains('just climaxed — still trembling, flushed'));
        expect(t, contains('sudden grey drift'));
        expect(t, contains('not sad about anything, and nothing {{user}} did'));
        expect(
          t, contains('cannot be answered'), reason: 'the drift is mood — the hard lock stays a hard lock',
        );

        final t2 = pcdText(Refractory.tenderness([0]), pcd: true);
        expect(t2, contains('sudden grey drift'));
        expect(t2, contains('closeness is still wanted'));
        expect(t2, contains('passes through on its own'));

        final t3 = pcdText(
          Refractory.fromJudgeTurns(6), pcd: true, mutual: true,
        );
        expect(t3, contains('sudden grey drift'));
        expect(
          t3, isNot(contains('came undone together')), reason: 'one rung per beat — the opt-in specific mood wins the slot',
        );

        // The hard rung's ordering has a guard; a refactor that flips only
        // the soft branch's order must trip one as well.
        final t4 = pcdText(Refractory.tenderness([0]), pcd: true, mutual: true);
        expect(t4, contains('sudden grey drift'));
        expect(t4, isNot(contains('the wind-down is shared')));

        expect(
          pcdText(Refractory.fromJudgeTurns(6), pcd: false, mutual: true), contains('came undone together'),
        );
        final plain = pcdText(Refractory.fromJudgeTurns(6), pcd: false);
        expect(plain, isNot(contains('grey drift')));
        expect(
          plain, contains('the body simply cannot respond yet'), reason: 'the PR 3 hard rung, byte for byte',
        );

        // The rung is opening-turn-only even while the window runs — the
        // window's later turns color the EMOTION eval, not the ladder.
        final t5 = pcdText(
          const Refractory(
            minutes: 10, total: 15, opened: true, soft: true, peaks: [10, 0],
          ), pcd: true,
        );
        expect(t5, contains('still humming from it'));
        expect(t5, isNot(contains('grey drift')));
      },
    );

    test('the grey rungs speak no gendered pronoun', () {
      final genders = RegExp(
        r'\b(she|her|hers|herself|he|him|his|himself)\b', caseSensitive: false,
      );
      for (final t in [
        pcdText(Refractory.fromJudgeTurns(6), pcd: true), pcdText(Refractory.tenderness([0]), pcd: true),
      ]) {
        expect(
          t, isNot(contains(genders)), reason:
              'the grey rungs interpolate \$name and speak of the ' 'body — never a gendered pronoun: $t',
        );
      }
    });

    test(
      'the grey note rides both eval lanes only when the window is open', () {
        final note = RealismPromptFragments.emotionSection(
          'Nia', const [], userName: 'You', pcdActive: true,
        );
        expect(note, contains('"wistful" or "tearful" is an honest read'));
        expect(note, contains('something unnameable after the peak'));
        expect(note, contains('NOT a reaction to You'));
        expect(
          note, contains('bond and trust stay exactly as they were'), reason:
              'the hard guard: dysphoria is weather, not a verdict on ' 'the bond — and the fused prompt must say so',
        );
        expect(
          RealismPromptFragments.emotionSection('Nia', const []), isNot(contains('grey')), reason: 'default reads are today\'s emotion rubric verbatim',
        );

        final emotional = RealismPromptBuilder.emotionalEvalPrompt(
          charName: 'Nia', userName: 'You', dossier: '', standing: '', recent: '', arousalEnabled: true, arousalLevel: 30, refractoryMinutesLeft: 45, pcdActive: true,
        );
        expect(emotional, contains('something unnameable after the peak'));
        expect(
          RealismPromptBuilder.emotionalEvalPrompt(
            charName: 'Nia', userName: 'You', dossier: '', standing: '', recent: '', arousalEnabled: true, arousalLevel: 30, refractoryMinutesLeft: 45,
          ), isNot(contains('unnameable after the peak')),
        );
        final fused = RealismPromptBuilder.oneShotEvalPrompt(
          charName: 'Nia', userName: 'You', dossier: '', standing: '', recent: '', arousalEnabled: true, arousalLevel: 30, pcdActive: true,
        );
        expect(fused, contains('bond and trust stay exactly as they were'));
        expect(
          RealismPromptBuilder.oneShotEvalPrompt(
            charName: 'Nia', userName: 'You', dossier: '', standing: '', recent: '', arousalEnabled: true, arousalLevel: 30,
          ), isNot(contains('unnameable after the peak')),
        );
      },
    );
  });
}
