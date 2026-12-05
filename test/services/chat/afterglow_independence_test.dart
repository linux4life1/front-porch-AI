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

// Afterglow depends on the Realism Engine. Full stop.
//
// THE BUG, as a user hit it: 18+ on, Realism Engine on, Afterglow on — and
// nothing ever happens. Arousal pins at 100 forever. The Porch Life row shows
// the switch live and ungreyed the whole time, because its one declared
// dependency is satisfied.
//
// The cooldown's only trigger is climax detection, and climax detection rode
// the needs-impact eval, which opens
//
//     if (!getNeedsSimEnabled() || !getRealismEnabled()) return;
//
// `CharacterCard.needsSimEnabled` DEFAULTS FALSE, so on most cards that eval
// never ran and Afterglow never started. A dependency nobody declared.
//
// TWO PROPERTIES ARE PINNED HERE, and the second exists because the first
// attempt at this fix got it wrong:
//
//   1. Climax does not route through Needs.
//   2. Climax runs POST-GENERATION. It reads the reply. An earlier draft moved
//      it onto the pre-generation arousal eval, which scores the USER's
//      message — it would have judged a reply that did not exist yet, lagged a
//      turn, re-fired on the same climax still in recent history, and put the
//      pre-gen judge in the business of scoring the character's own words,
//      which the settled rule forbids because a reroll would reroll it.
//      The full unit and golden suites were GREEN on that version. Nothing
//      tested when it ran. That is what the second group is for.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/afterglow_pass.dart';
import 'package:front_porch_ai/services/chat/climax_eval.dart';
import 'package:front_porch_ai/services/chat/group_realism_store.dart';
import 'package:front_porch_ai/services/chat/nsfw_service.dart';
import 'package:front_porch_ai/services/chat/refractory.dart';
import 'package:front_porch_ai/services/chat/realism_scope.dart';
import 'package:front_porch_ai/services/chat/realism_tools.dart';
import 'package:front_porch_ai/services/chat/session_state.dart';
import 'package:front_porch_ai/services/group_turn_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the check asks one question, and asks it well', () {
    test('the prompt carries the criteria, both schema fields are required, '
        'and a loose backend still gets read correctly', () {
      final p = ClimaxEval.buildPrompt(
        charName: 'Jennifer', reply: 'she shuddered and went limp', recentExchange: '', toolsMode: false,
      );

      expect(p, contains('CLIMAX DETECTION'));
      expect(
        p, contains('are NOT a climax'), reason:
            'without explicit criteria a model — especially a reasoning ' 'one — almost never answers true, and the Lust bar stays pinned ' 'at the top forever',
      );
      expect(
        p, contains('she shuddered and went limp'), reason:
            'it judges the REPLY; a prompt without the reply in it is ' 'judging nothing',
      );

      final params =
          ClimaxEval.tools.single['function']['parameters']
              as Map<String, dynamic>;

      expect(
        params['required'], containsAll(['is_climax', 'refractory_turns']), reason:
            'optional means never emitted — a model fills in what the ' 'schema demands and skips what it does not, which is how orgasm '
            'detection was silently off on every tools-capable backend once ' 'before',
      );

      // A true verdict yields the refractory, false yields nothing.
      expect(
        ClimaxEval.parseRefractory('{"is_climax":true,"refractory_turns":6}'), 6,
      );
      expect(
        ClimaxEval.parseRefractory('{"is_climax":false,"refractory_turns":0}'), isNull,
      );

      expect(
        ClimaxEval.parseRefractory(
          '{"is_climax":"true","refractory_turns":"4"}',
        ), 4, reason: 'quoted values are the local-model floor',
      );
      expect(
        ClimaxEval.parseRefractory('{"is_climax":true}'), 5, reason:
            'a missing refractory must not discard a climax that WAS ' 'reported — fall back to the middle of the range',
      );
      expect(
        ClimaxEval.parseRefractory('{"is_climax":true,"refractory_turns":99}'), 12, reason:
            'and it stays clamped — to the widened 0-12 ceiling (the ' 'Afterglow overhaul widened the range on purpose)',
      );
      expect(ClimaxEval.parseRefractory(null), isNull);
      expect(ClimaxEval.parseRefractory('nonsense'), isNull);
    });
  });

  test('the realism tools no longer carry it either', () {
    for (final tool in [
      kEmotionalEvalTools, kOneShotEvalTools, kNeedsImpactEvalTools,
    ]) {
      final params =
          tool.single['function']['parameters'] as Map<String, dynamic>;
      expect((params['properties'] as Map).containsKey('is_climax'), isFalse);
    }
  });

  // THE PERSONALITY JUDGE (docs/design/afterglow-recovery-overhaul.md PR 1).
  // Every character refracted at ~6 turns because two commits deleted the
  // card's input to the cooldown number: the June consolidation dropped the
  // guidance sentence, the August extraction dropped the personality itself,
  // and the parser's floor turned the judge's "0 — no cooldown" into a
  // 15-minute lock. These guards pin all three restorations.
  group('the judge sees who the character is', () {
    test('the physiology reaches the standalone prompt, the rubric is '
        'de-anchored with no traits line when nothing is authored, and a 0 ' 'verdict survives the parser', () {
      final p = ClimaxEval.buildPrompt(
        charName: 'Vera', reply: 'she shuddered and went limp', recentExchange: '', toolsMode: false, physiology: 'insatiable, recovers in minutes',
      );

      expect(p, contains('insatiable, recovers in minutes'));
      expect(
        p, contains('use their traits to decide'), reason:
            'the guidance sentence is what made the April judge personality-' 'aware; dropping it in June is half the "everyone refracts ~6" ' 'report',
      );
      expect(p, contains('0 to 12'));
      expect(p, contains('0 is a valid, common answer'));

      // The rubric is de-anchored: no numeric tilt toward a long lock.
      final rubric = ClimaxEval.rubric('Vera');
      expect(rubric, isNot(contains('3 to 7')));
      expect(rubric, isNot(contains('~6-7')));
      expect(rubric, isNot(contains('~3 for')));

      // An empty physiology omits the traits line.
      expect(rubric, isNot(contains('Who Vera is')));
      expect(ClimaxEval.rubric('Vera', ''), rubric);

      expect(
        ClimaxEval.parseRefractory('{"is_climax":true,"refractory_turns":0}'), 0, reason:
            'the old clamp(1, 10) silently turned "no cooldown needed" into ' 'a 15-minute lock — no refractory was inexpressible',
      );
    });

    group('physiologyFor reads the card in the agreed order', () {
      CharacterCard card({
        String personality = '', String description = '', List<String> into = const [], List<String> notInto = const [],
      }) => CharacterCard(
        name: 'Vera', personality: personality, description: description, frontPorchExtensions: FrontPorchExtensions(
          intimateInto: into, intimateNotInto: notInto,
        ),
      );

      test('intimate preferences come first, a blank personality falls back '
          'to the description, the slot is capped at 600 chars, and nothing ' 'authored yields nothing', () {
        final p = ClimaxEval.physiologyFor(
          card(
            personality: 'insatiable, recovers in minutes', into: const ['long slow mornings'], notInto: const ['being rushed'],
          ),
        );
        expect(
          p.indexOf('Into: long slow mornings'), lessThan(p.indexOf('insatiable')), reason: 'authored intimate preferences are the sharper signal',
        );
        expect(p, contains('Not into: being rushed'));

        expect(
          ClimaxEval.physiologyFor(card(description: 'a reserved clockmaker')), contains('a reserved clockmaker'),
        );

        expect(
          ClimaxEval.physiologyFor(card(personality: 'x' * 900)).length, 600,
        );

        expect(ClimaxEval.physiologyFor(card()), isEmpty);
        expect(ClimaxEval.physiologyFor(null), isEmpty);
      });
    });

    test('a group judges the reply speaker, never another member', () async {
      final groupMap = <String, Map<String, dynamic>>{};
      final nsfw = NsfwService(
        getGroupInt: (id, key) => (groupMap[id]?[key] as num?)?.toInt() ?? 0, getGroupValue: (id, key) => groupMap[id]?[key], setGroupValue: (id, key, v) {
          (groupMap[id] ??= {})[key] = v;
        },
      );
      nsfw.loadNsfwScalars(arousalLevel: 80, nsfwCooldownEnabled: true);

      // Ada leads the roster; Vera spoke this turn. Post-gen has already
      // made the active character the speaker — the pass must read HER card.
      final ada = CharacterCard(
        name: 'Ada', personality: 'reserved, allergic to spontaneity',
      )..dbId = 'ada';
      final vera = CharacterCard(
        name: 'Vera', personality: 'insatiable, recovers in minutes', frontPorchExtensions: FrontPorchExtensions(
          intimateInto: const ['long slow mornings'],
        ),
      )..dbId = 'vera';

      var prompt = '';
      final eval = ClimaxEval(
        fire:
            ({
              required debugLabel, required tools, required buildPrompt,
            }) async {
              prompt = buildPrompt(toolsMode: false);
              return '{"is_climax":true,"refractory_turns":2}';
            },
      );
      final messages = [
        ChatMessage(
          text: 'she shuddered and went limp', sender: 'Vera', isUser: false,
        ),
      ];
      final scope = RealismScope.of(
        session: ChatSessionState()
          ..messages.addAll(messages) ..activeCharacter = vera ..groupManager = (GroupTurnManager()
            ..enterGroup(GroupChat(id: 'g1', name: 'The porch'), [ada, vera])),
        observerMode: () => false, realismEnabled: () => true, needsSimEnabled: () => false, realismSettings: () => throw UnimplementedError(), clockRunning: () => false,
        characterIdFor: (c) => c.dbId ?? '', groups: GroupRealismStore(
          isGroup: () => true, groupCharacters: () => [ada, vera], characterIdFor: (c) => c.dbId ?? '', hostId: () => 'g1', activeCharacter: () => vera, isGenerating: () => false,
          nextCharacter: () => null, workFieldsFor: (_) => throw UnimplementedError(),
        ), needs: () => throw UnimplementedError(), relationship: () => throw UnimplementedError(), nsfw: () => nsfw, time: () => throw UnimplementedError(), pending: () => null, setPending: (_) {},
        emotion: () => '', setEmotion: (_) {}, intensity: () => '', setIntensity: (_) {}, cause: () => '', setCause: (_) {}, heldTurns: () => 0, setHeldTurns: (_) {}, saveChat: () async {},
        notify: () {},
      );
      final pass = AfterglowPass(
        scope, eval, fusedReply: () => null, isGuestAuthoredMessage: (_) => false, resolveGroupSpeakerForMessage: (_) => null,
      );

      await pass.runClimaxPass('she shuddered and went limp');

      expect(prompt, contains('about Vera'));
      expect(
        prompt, contains('insatiable, recovers in minutes'), reason: 'the judge must see the SPEAKER\'s traits',
      );
      expect(prompt, contains('Into: long slow mornings'));
      expect(
        prompt, isNot(contains('allergic to spontaneity')), reason:
            'the nsfw_injection group contract: never the previous ' 'speaker\'s card — that is how one body gets another\'s cooldown',
      );
      expect(nsfw.refractoryMinutesRemaining, 30);
    });
  });

  // Recovery overhaul PR 2: the speaker's card carries a fixed recovery
  // length (and a mode), and at climax that number — not the judge's —
  // opens the refractory. Two cards, two fates: the pass must read the
  // SPEAKER's profile and never the roster-mate's.
  group("the card's fixed recovery minutes rule at climax", () {
    Future<NsfwService> climaxWith({
      required FrontPorchExtensions? speakerExt, required int judgeTurns,
    }) async {
      final groupMap = <String, Map<String, dynamic>>{};
      final nsfw = NsfwService(
        getGroupInt: (id, key) => (groupMap[id]?[key] as num?)?.toInt() ?? 0, getGroupValue: (id, key) => groupMap[id]?[key], setGroupValue: (id, key, v) {
          (groupMap[id] ??= {})[key] = v;
        },
      );
      nsfw.loadNsfwScalars(arousalLevel: 80, nsfwCooldownEnabled: true);

      // Ada is on the roster with a DIFFERENT fixed length; Vera spoke, so
      // only Vera's number may land.
      final ada = CharacterCard(
        name: 'Ada', frontPorchExtensions: FrontPorchExtensions(
          recovery: const RecoveryProfile(
            recoveryMode: kRecoveryModeHard, recoveryMinutes: 90,
          ),
        ),
      )..dbId = 'ada';
      final vera = CharacterCard(name: 'Vera', frontPorchExtensions: speakerExt)
        ..dbId = 'vera';

      final eval = ClimaxEval(
        fire:
            ({
              required debugLabel, required tools, required buildPrompt,
            }) async => '{"is_climax":true,"refractory_turns":$judgeTurns}',
      );
      final messages = [
        ChatMessage(
          text: 'she shuddered and went limp', sender: 'Vera', isUser: false,
        ),
      ];
      final scope = RealismScope.of(
        session: ChatSessionState()
          ..messages.addAll(messages) ..activeCharacter = vera ..groupManager = (GroupTurnManager()
            ..enterGroup(GroupChat(id: 'g1', name: 'The porch'), [ada, vera])),
        observerMode: () => false, realismEnabled: () => true, needsSimEnabled: () => false, realismSettings: () => throw UnimplementedError(), clockRunning: () => false,
        characterIdFor: (c) => c.dbId ?? '', groups: GroupRealismStore(
          isGroup: () => true, groupCharacters: () => [ada, vera], characterIdFor: (c) => c.dbId ?? '', hostId: () => 'g1', activeCharacter: () => vera, isGenerating: () => false,
          nextCharacter: () => null, workFieldsFor: (_) => throw UnimplementedError(),
        ), needs: () => throw UnimplementedError(), relationship: () => throw UnimplementedError(), nsfw: () => nsfw, time: () => throw UnimplementedError(), pending: () => null, setPending: (_) {},
        emotion: () => '', setEmotion: (_) {}, intensity: () => '', setIntensity: (_) {}, cause: () => '', setCause: (_) {}, heldTurns: () => 0, setHeldTurns: (_) {}, saveChat: () async {},
        notify: () {},
      );
      await AfterglowPass(
        scope, eval, fusedReply: () => null, isGuestAuthoredMessage: (_) => false, resolveGroupSpeakerForMessage: (_) => null,
      ).runClimaxPass('she shuddered and went limp');
      return nsfw;
    }

    test("the speaker's fixed minutes replace the judge number, a \"None\" "
        "card starts no refractory however long the judge called, and a card "
        "with no profile keeps the judge's number untouched", () async {
      final nsfw = await climaxWith(
        speakerExt: FrontPorchExtensions(
          recovery: const RecoveryProfile(
            recoveryMode: kRecoveryModeHard, recoveryMinutes: 20,
          ),
        ), judgeTurns: 2,
      );
      expect(
        nsfw.refractoryMinutesRemaining, 20, reason: 'the card fixes the length; the judge only ever suggested it',
      );

      final none = await climaxWith(
        speakerExt: FrontPorchExtensions(
          recovery: const RecoveryProfile(
            recoveryMode: kRecoveryModeHard, recoveryMinutes: 0,
          ),
        ), judgeTurns: 3,
      );
      expect(none.refractory, Refractory.none);
      expect(none.arousalLevel, 0, reason: 'the climax still happened');

      // PR 1 behaviour survives PR 2 byte-for-byte for every card that was
      // never edited: judge says 2, the lock is 2 × 15.
      final untouched = await climaxWith(speakerExt: null, judgeTurns: 2);
      expect(untouched.refractoryMinutesRemaining, 30);
    });
  });

  // Recovery overhaul PR 3: the resolved kind now picks the PHYSICS. A soft
  // card — explicit or the `auto` prior on a female card — gets the fixed
  // tenderness window and a peak instead of a lock, the reply is stamped
  // with the whole pre-climax body, and a Continue of that reply adds no
  // peak. The roster-mate rule still holds: only the speaker's card moves.
  group('the soft gate lands at climax (PR 3)', () {
    Future<({NsfwService nsfw, List<ChatMessage> messages})> softClimaxWith({
      required FrontPorchExtensions? speakerExt, int judgeTurns = 6, bool replyAlreadyStamped = false,
    }) async {
      final nsfw = NsfwService(
        getGroupInt: (_, _) => 0, getGroupValue: (_, _) => null, setGroupValue: (_, _, _) {},
      );
      nsfw.loadNsfwScalars(arousalLevel: 100, nsfwCooldownEnabled: true);

      final messages = [
        ChatMessage(
          text: 'she shuddered and went limp', sender: 'Vera', isUser: false, metadata: replyAlreadyStamped
              ? {
                  'climax_triggered': true, 'pre_climax_arousal': 100, 'pre_climax_refractory': Refractory.none.toSnapshot(),
                }
              : null,
        ),
      ];
      final vera = CharacterCard(name: 'Vera', frontPorchExtensions: speakerExt)
        ..dbId = 'vera';

      final eval = ClimaxEval(
        fire:
            ({
              required debugLabel, required tools, required buildPrompt,
            }) async => '{"is_climax":true,"refractory_turns":$judgeTurns}',
      );
      final scope = RealismScope.of(
        session: ChatSessionState()
          ..messages.addAll(messages) ..activeCharacter = vera,
        observerMode: () => false, realismEnabled: () => true, needsSimEnabled: () => false, realismSettings: () => throw UnimplementedError(), clockRunning: () => false,
        characterIdFor: (c) => c.dbId ?? '', groups: GroupRealismStore(
          isGroup: () => false, groupCharacters: () => [vera], characterIdFor: (c) => c.dbId ?? '', hostId: () => 'vera', activeCharacter: () => vera, isGenerating: () => false,
          nextCharacter: () => null, workFieldsFor: (_) => throw UnimplementedError(),
        ), needs: () => throw UnimplementedError(), relationship: () => throw UnimplementedError(), nsfw: () => nsfw, time: () => throw UnimplementedError(), pending: () => null, setPending: (_) {},
        emotion: () => '', setEmotion: (_) {}, intensity: () => '', setIntensity: (_) {}, cause: () => '', setCause: (_) {}, heldTurns: () => 0, setHeldTurns: (_) {}, saveChat: () async {},
        notify: () {},
      );
      await AfterglowPass(
        scope, eval, fusedReply: () => null, isGuestAuthoredMessage: (_) => false, resolveGroupSpeakerForMessage: (_) => null,
      ).runClimaxPass('she shuddered and went limp');
      return (nsfw: nsfw, messages: messages);
    }

    test('an explicit soft card lands the window and one peak, not a lock; '
        'auto follows the card\'s sex; and a Continue of the climax reply ' 'restarts the window with no new peak', () async {
      final r = await softClimaxWith(
        speakerExt: FrontPorchExtensions(
          recovery: const RecoveryProfile(recoveryMode: kRecoveryModeSoft),
        ),
      );
      expect(
        r.nsfw.refractory, const Refractory(
          minutes: kTendernessWindowMinutes, total: kTendernessWindowMinutes, soft: true, peaks: [0],
          // PR 4: the judge's number still seeds the warmth tail — half
          // of the lock a hard body would have taken (6 × 15 → 45).
          tail: Refractory(minutes: 45, total: 45),
        ), reason:
            'the judge\'s 6 × 15 never applies to a soft body — the window ' 'is fixed and the peak is stamped (decision 4)',
      );
      expect(
        r.nsfw.arousalLevel, 90, reason: 'peak 1 from 100 costs 10 — arousal stays up',
      );
      final meta = r.messages.last.activeMetadata!;
      expect(meta['climax_triggered'], isTrue);
      expect(
        meta['pre_climax_refractory'], isA<Map>(), reason: 'the whole pre-climax body rides beside the arousal',
      );

      // auto + a female card resolves to the same soft landing.
      final female = await softClimaxWith(
        speakerExt: FrontPorchExtensions(sex: 'female'),
      );
      expect(female.nsfw.refractory.soft, isTrue);
      expect(female.nsfw.refractoryMinutesRemaining, kTendernessWindowMinutes);

      // auto + a male card keeps the hard lock and the zero.
      final male = await softClimaxWith(
        speakerExt: FrontPorchExtensions(sex: 'man'), judgeTurns: 2,
      );
      expect(male.nsfw.refractory.soft, isFalse);
      expect(male.nsfw.refractoryMinutesRemaining, 30);
      expect(male.nsfw.arousalLevel, 0);

      final continued = await softClimaxWith(
        speakerExt: FrontPorchExtensions(
          recovery: const RecoveryProfile(recoveryMode: kRecoveryModeSoft),
        ), replyAlreadyStamped: true,
      );
      expect(
        continued.nsfw.arousalLevel, 100, reason: 'the re-verdict charges no second peak cost',
      );
      expect(
        continued.nsfw.refractoryPeaksLastHour, 0, reason: 'no peak was added',
      );
      expect(
        continued.nsfw.refractoryMinutesRemaining, kTendernessWindowMinutes, reason: 'the window still restarts',
      );
    });
  });

  // Recovery overhaul PR 5: the mutual flag rides the SAME verdict onto
  // the receipt — stamped only when the judge says both came, and never
  // assumed from a missing key. The mutual ladder beat reads this stamp.
  group('the mutual stamp rides the climax receipt (PR 5)', () {
    Future<List<ChatMessage>> mutualClimaxWith(
      String verdict, {
      String? fused, bool continueOntoStampedClimax = false,
    }) async {
      final nsfw = NsfwService(
        getGroupInt: (_, _) => 0, getGroupValue: (_, _) => null, setGroupValue: (_, _, _) {},
      );
      nsfw.loadNsfwScalars(arousalLevel: 100, nsfwCooldownEnabled: true);

      final messages = [
        ChatMessage(
          text: 'she shuddered and went limp', sender: 'Vera', isUser: false, metadata: continueOntoStampedClimax
              ? {
                  'climax_triggered': true, 'pre_climax_arousal': 100, 'pre_climax_refractory': Refractory.none.toSnapshot(),
                }
              : null,
        ),
      ];
      final vera = CharacterCard(name: 'Vera')..dbId = 'vera';

      // A GIVEN verdict per test — the fake never varies it by
      // personality (CLAUDE.md "No stub tests"). With [fused] set the
      // standalone call must not even fire: the fused slice answers.
      final eval = ClimaxEval(
        fire:
            ({
              required debugLabel, required tools, required buildPrompt,
            }) async {
              if (fused != null) {
                throw StateError('standalone call fired on a fused turn');
              }
              return verdict;
            },
      );
      final scope = RealismScope.of(
        session: ChatSessionState()
          ..messages.addAll(messages) ..activeCharacter = vera,
        observerMode: () => false, realismEnabled: () => true, needsSimEnabled: () => false, realismSettings: () => throw UnimplementedError(), clockRunning: () => false,
        characterIdFor: (c) => c.dbId ?? '', groups: GroupRealismStore(
          isGroup: () => false, groupCharacters: () => [vera], characterIdFor: (c) => c.dbId ?? '', hostId: () => 'vera', activeCharacter: () => vera, isGenerating: () => false,
          nextCharacter: () => null, workFieldsFor: (_) => throw UnimplementedError(),
        ), needs: () => throw UnimplementedError(), relationship: () => throw UnimplementedError(), nsfw: () => nsfw, time: () => throw UnimplementedError(), pending: () => null, setPending: (_) {},
        emotion: () => '', setEmotion: (_) {}, intensity: () => '', setIntensity: (_) {}, cause: () => '', setCause: (_) {}, heldTurns: () => 0, setHeldTurns: (_) {}, saveChat: () async {},
        notify: () {},
      );
      await AfterglowPass(
        scope, eval, fusedReply: () => fused, isGuestAuthoredMessage: (_) => false, resolveGroupSpeakerForMessage: (_) => null,
      ).runClimaxPass('she shuddered and went limp');
      return messages;
    }

    test('the mutual flag rides the verdict onto the receipt: a mutual '
        'verdict stamps it, a solo verdict and a missing key stamp nothing ' 'new, the fused slice carries it through the same parser, and a '
        'Continue can raise it without un-stamping it', () async {
      final messages = await mutualClimaxWith(
        '{"is_climax":true,"refractory_turns":6,"user_climaxed":true}',
      );
      final meta = messages.last.activeMetadata!;
      expect(meta['climax_triggered'], isTrue);
      expect(
        meta['user_climaxed'], isTrue, reason: 'the mutual beat is carried by the reply that earned it',
      );

      final solo = await mutualClimaxWith(
        '{"is_climax":true,"refractory_turns":6,"user_climaxed":false}',
      );
      expect(solo.last.activeMetadata!['climax_triggered'], isTrue);
      expect(
        solo.last.activeMetadata!['user_climaxed'], isNull, reason: 'absence is the default the whole stack already reads',
      );

      // A missing key reads solo — mutual is never assumed.
      final missing = await mutualClimaxWith(
        '{"is_climax":true,"refractory_turns":6}',
      );
      expect(missing.last.activeMetadata!['user_climaxed'], isNull);

      // One call answers all bookkeeping on a fused turn: the mutual flag
      // must ride that answer, not a second climax call.
      final fusedMessages = await mutualClimaxWith(
        '', fused:
            '{"is_climax":true,"refractory_turns":6,"user_climaxed":' '"true"}',
      );
      final fusedMeta = fusedMessages.last.activeMetadata!;
      expect(fusedMeta['climax_triggered'], isTrue);
      expect(fusedMeta['user_climaxed'], isTrue);

      // Hostile review M1: the first-reading guard keeps the receipt's BODY
      // from the first reading, but a continuation's MUTUAL verdict must
      // still merge — the lock re-arms on that branch, and the opening turn
      // it creates must not speak the solitary rung for a beat the judge
      // just declared shared.
      final raised = await mutualClimaxWith(
        '{"is_climax":true,"refractory_turns":6,"user_climaxed":true}', continueOntoStampedClimax: true,
      );
      final raisedMeta = raised.last.activeMetadata!;
      expect(
        raisedMeta['user_climaxed'], isTrue, reason:
            'mutual merges monotonically — never invented, never held ' 'hostage by the first reading',
      );
      expect(
        raisedMeta['pre_climax_arousal'], 100, reason: 'the first reading still owns the receipt body',
      );

      // A Continue saying solo never un-stamps and never invents.
      final soloContinue = await mutualClimaxWith(
        '{"is_climax":true,"refractory_turns":6,"user_climaxed":false}', continueOntoStampedClimax: true,
      );
      expect(
        soloContinue.last.activeMetadata!['user_climaxed'], isNull, reason:
            'a solo continuation leaves the receipt as the first ' 'reading wrote it',
      );
    });
  });

  group('the grey-drift roll rides the first reading (PR 8)', () {
    Future<List<ChatMessage>> climaxWithPcd(
      String pcdMood, List<double> draws, {
      bool continueOntoStampedClimax = false,
    }) async {
      final nsfw = NsfwService(
        getGroupInt: (_, _) => 0, getGroupValue: (_, _) => null, setGroupValue: (_, _, _) {},
      );
      nsfw.loadNsfwScalars(arousalLevel: 100, nsfwCooldownEnabled: true);

      final messages = [
        ChatMessage(
          text: 'she shuddered and went limp', sender: 'Vera', isUser: false, metadata: continueOntoStampedClimax
              ? {
                  'climax_triggered': true, 'pre_climax_arousal': 100, 'pre_climax_refractory': Refractory.none.toSnapshot(),
                }
              : null,
        ),
      ];
      final vera = CharacterCard(
        name: 'Vera', frontPorchExtensions: FrontPorchExtensions(
          recovery: RecoveryProfile(pcdMood: pcdMood),
        ),
      )..dbId = 'vera';

      // Scripted draws, one per roll this pass dares to take. Exhausting
      // the script THROWS, so a pass drawing more than its dial may, or
      // an `off` card drawing at all, fails loudly instead of silently
      // consuming randomness it should never touch.
      final queue = draws.iterator;
      double nextDraw() {
        if (!queue.moveNext()) {
          throw StateError('the roll drew past the script');
        }
        return queue.current;
      }

      final eval = ClimaxEval(
        fire:
            ({
              required debugLabel, required tools, required buildPrompt,
            }) async => '{"is_climax":true,"refractory_turns":6}',
      );
      final scope = RealismScope.of(
        session: ChatSessionState()
          ..messages.addAll(messages) ..activeCharacter = vera,
        observerMode: () => false, realismEnabled: () => true, needsSimEnabled: () => false, realismSettings: () => throw UnimplementedError(), clockRunning: () => false,
        characterIdFor: (c) => c.dbId ?? '', groups: GroupRealismStore(
          isGroup: () => false, groupCharacters: () => [vera], characterIdFor: (c) => c.dbId ?? '', hostId: () => 'vera', activeCharacter: () => vera, isGenerating: () => false,
          nextCharacter: () => null, workFieldsFor: (_) => throw UnimplementedError(),
        ), needs: () => throw UnimplementedError(), relationship: () => throw UnimplementedError(), nsfw: () => nsfw, time: () => throw UnimplementedError(), pending: () => null, setPending: (_) {},
        emotion: () => '', setEmotion: (_) {}, intensity: () => '', setIntensity: (_) {}, cause: () => '', setCause: (_) {}, heldTurns: () => 0, setHeldTurns: (_) {}, saveChat: () async {},
        notify: () {},
      );
      await AfterglowPass(
        scope, eval, fusedReply: () => null, isGuestAuthoredMessage: (_) => false, resolveGroupSpeakerForMessage: (_) => null, randomSource: nextDraw,
      ).runClimaxPass('she shuddered and went limp');
      return messages;
    }

    test(
      'the dial and the draw decide the beat: a rare dial with a low draw ' 'stamps it, the boundary is strict, sometimes takes what rare '
      'declines, off never draws, and a continuation never re-rolls', () async {
        final messages = await climaxWithPcd(kPcdMoodRare, [0.10]);
        final meta = messages.last.activeMetadata!;
        expect(meta['climax_triggered'], isTrue);
        expect(
          meta['pcd'], isTrue, reason: '0.10 < 0.15 — the rare dial takes the beat',
        );

        // The boundary is strict — exactly the rate misses.
        final boundary = await climaxWithPcd(kPcdMoodRare, [0.15]);
        expect(boundary.last.activeMetadata!['pcd'], isNull);

        // sometimes takes what rare declines.
        final missed = await climaxWithPcd(kPcdMoodRare, [0.30]);
        expect(missed.last.activeMetadata!['pcd'], isNull);
        final hit = await climaxWithPcd(kPcdMoodSometimes, [0.30]);
        expect(hit.last.activeMetadata!['pcd'], isTrue);

        // Empty script: ANY draw throws, so this proves the short-circuit —
        // an off card cannot shift the sequence a later dial change sees.
        final off = await climaxWithPcd(kPcdMoodOff, []);
        expect(off.last.activeMetadata!['climax_triggered'], isTrue);
        expect(off.last.activeMetadata!['pcd'], isNull);

        // Empty script again: the continue branch must not draw. Regen of
        // the climax itself re-runs the FIRST-reading branch and re-rolls;
        // a continuation only ever merges what the new text declares.
        final continued = await climaxWithPcd(
          kPcdMoodSometimes, [], continueOntoStampedClimax: true,
        );
        expect(continued.last.activeMetadata!['pcd'], isNull);
      },
    );
  });

  group('the grey-drift window runs on history alone (PR 8)', () {
    ChatMessage beat({bool pcd = false}) => ChatMessage(
      text: 'the peak', sender: 'Vera', isUser: false, metadata: {'climax_triggered': true, if (pcd) 'pcd': true},
    );
    ChatMessage reply({String sender = 'Vera', bool user = false}) =>
        ChatMessage(text: 'after', sender: sender, isUser: user);
    ChatMessage plain() =>
        ChatMessage(text: 'before', sender: 'Vera', isUser: false);

    bool window(
      List<ChatMessage> messages, {
      String? speakerId, String Function(ChatMessage)? speakerOf,
    }) => pcdWindowActive(
      messages: messages, speakerId: speakerId, isUser: (m) => m.isUser, climaxStamped: (m) => m.activeMetadata?['climax_triggered'] == true, pcdStamped: (m) => m.activeMetadata?['pcd'] == true,
      speakerOf: speakerOf ?? (m) => m.sender,
    );

    test('the window runs on the stamped beat alone: two replies carry it '
        'and the third closes it, user turns and status banners never spend ' 'a tick, a fresh climax or a missing stamp closes it, and a group ' 'runs one window per body', () {
      // The opening turn runs on the stamped beat.
      expect(window([plain(), beat(pcd: true)]), isTrue);

      // Two replies carry the window, the third closes it.
      expect(window([beat(pcd: true), reply(), reply()]), isTrue);
      expect(window([beat(pcd: true), reply(), reply(), reply()]), isFalse);

      // User turns do not advance the clock.
      expect(
        window([beat(pcd: true), reply(user: true), reply(user: true)]), isTrue,
      );

      // A fresh solo climax closes the older grey beat.
      expect(
        window([beat(pcd: true), reply(), beat()]), isFalse, reason: 'the newest climax owns the body — no reviving stale weather',
      );

      // A climax without the stamp opens nothing.
      expect(window([plain(), beat()]), isFalse);

      // Status banners are weather, not story — they never spend a tick.
      // 1:1 has no speaker filter to hide behind: a backend-down banner
      // rides the timeline as sender System, isUser false. The window
      // counts the speaker's REPLIES, never the ops furniture
      // (_refractoryBeatMinutes in the leaf lives by the same law).
      final banner = ChatMessage(
        text: 'Generation failed — trying again', sender: 'System', isUser: false,
      );
      expect(
        window([beat(pcd: true), reply(), banner, banner, reply()]), isTrue, reason: 'two real replies advance the clock to 2; banners do not',
      );
      expect(
        window([
          beat(pcd: true), banner, banner, banner, reply(), reply(), reply(),
        ]), isFalse, reason: 'the third REAL reply still closes it',
      );

      // Group windows run per body: Vera's grey window does not burn in
      // Bo's turns, and Bo's plain turns do not inherit Vera's beat.
      final history = [
        beat(pcd: true), reply(sender: 'Bo'), reply(sender: 'Bo'), reply(sender: 'Bo'),
      ];
      expect(window(history, speakerId: 'Vera'), isTrue);
      expect(window(history, speakerId: 'Bo'), isFalse);
    });
  });

  // The standalone judge call (one bookkeeping question live, as in a group
  // in Director mode with Pockets off) is the pass's only await: a chat
  // switched off while it is out must not take the climax it answers.
  test('Afterglow switched off while the climax judge is out: the climax '
      'lands nothing', () async {
    var switchedOn = true;
    final nsfw = NsfwService(
      getGroupInt: (id, key) => 0, getGroupValue: (id, key) => null, setGroupValue: (id, key, v) {}, afterglowOn: () => switchedOn,
    );
    nsfw.loadNsfwScalars(arousalLevel: 80, nsfwCooldownEnabled: true);
    final mara = CharacterCard(name: 'Mara')..dbId = 'mara';
    final verdict = Completer<String?>();
    final eval = ClimaxEval(
      fire: ({required debugLabel, required tools, required buildPrompt}) =>
          verdict.future,
    );
    final messages = [
      ChatMessage(
        text: 'she shuddered and went limp', sender: 'Mara', isUser: false,
      ),
    ];
    final scope = RealismScope.of(
      session: ChatSessionState()
        ..messages.addAll(messages) ..activeCharacter = mara,
      observerMode: () => false, realismEnabled: () => true, needsSimEnabled: () => false, realismSettings: () => throw UnimplementedError(), clockRunning: () => false,
      characterIdFor: (c) => c.dbId ?? '', groups: GroupRealismStore(
        isGroup: () => false, groupCharacters: () => const [], characterIdFor: (c) => c.dbId ?? '', hostId: () => 'mara', activeCharacter: () => mara, isGenerating: () => false,
        nextCharacter: () => null, workFieldsFor: (_) => throw UnimplementedError(),
      ), needs: () => throw UnimplementedError(), relationship: () => throw UnimplementedError(), nsfw: () => nsfw, time: () => throw UnimplementedError(), pending: () => null, setPending: (_) {},
      emotion: () => '', setEmotion: (_) {}, intensity: () => '', setIntensity: (_) {}, cause: () => '', setCause: (_) {}, heldTurns: () => 0, setHeldTurns: (_) {}, saveChat: () async {},
      notify: () {},
    );
    final pass = AfterglowPass(
      scope, eval, fusedReply: () => null, isGuestAuthoredMessage: (_) => false, resolveGroupSpeakerForMessage: (_) => null,
    );

    final running = pass.runClimaxPass('she shuddered and went limp');
    await Future<void>.delayed(Duration.zero);
    switchedOn = false;
    verdict.complete('{"is_climax":true,"refractory_turns":2}');
    await running;

    expect(nsfw.refractory.running, isFalse);
    expect(messages.single.activeMetadata?['climax_triggered'], isNull);
  });
}
