// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/doors/turn/gen_turn.dart';
import 'package:front_porch_ai/services/chat/inner_life.dart';
import 'package:front_porch_ai/services/chat/mood_physics.dart';
import 'package:front_porch_ai/services/chat/llm_eval_engine/eval_window.dart';
import 'package:front_porch_ai/services/group_turn_manager.dart';

void main() {
  test('a held mood can gain a different feeling from fresh evidence', () {
    const old = MoodState(
      label: 'blissful',
      intensity: 'moderate',
      cause: 'A peaceful morning together',
    );
    final held = old.copyWith(held: 1);
    InnerLife read(String cause) => const InnerLife.empty().accept(
      old,
      held,
      '{"emotion":"blissful","emotion_intensity":"moderate",'
      '"emotion_change":"held","emotion_cause":"$cause"}',
      scene: 'My promotion requires a move next week.',
    );
    final life = read(
      'Proud of their promotion but worried about the distance',
    );
    expect(life.cue?.label, 'nervousness');
    expect(life.feelings.single.why, contains('distance'));
    expect(life.cue?.open, isFalse);
    expect(InnerLife.read(life.encoded).feelings.single.label, 'nervousness');
    expect(
      read('Proud of her, yet terrified of separation').cue?.label,
      'fear',
    );
    expect(
      read('Proud but no longer worried about distance').feelings,
      isEmpty,
    );
    expect(read('Proud but they are worried about distance').feelings, isEmpty);
    expect(read('Proud but I feel their fear of failure').feelings, isEmpty);
    expect(read('Proud of their promotion').feelings, isEmpty);
    expect(read(old.cause).feelings, isEmpty);
  });

  test('mixed reactions respect which emotion already leads', () {
    const lead = MoodState(label: 'afraid', intensity: 'strong');
    final mixed = const InnerLife.empty().advance(
      MoodState.neutral,
      lead,
      'Proud of his achievement but scared of losing him',
    );
    expect(mixed.cue?.label, 'pride');
    expect(mixed.feelings.single.why, contains('achievement'));
    final wistful = const InnerLife.empty().advance(
      MoodState.neutral,
      const MoodState(label: 'wistful', intensity: 'moderate'),
      'Proud of them, but the distance is already closing in',
    );
    expect(wistful.cue?.label, 'pride');
    expect(wistful.cue?.why, 'proud of them');
    final mixedLoss = const InnerLife.empty().advance(
      MoodState.neutral,
      const MoodState(label: 'wistful', intensity: 'moderate'),
      'Proud of them but scared of losing them',
    );
    expect(mixedLoss.cue?.label, 'pride');
  });

  test('a dream is not dialogue in the user scoring window', () {
    final scene = [
      ChatMessage(sender: 'Alex', isUser: true, text: 'I have news.'),
      ChatMessage(sender: 'Rae', isUser: false, text: 'Tell me.'),
      ChatMessage(
        sender: 'Rae',
        isUser: false,
        text: 'We sailed to the moon.',
        metadata: {'is_dream': true},
      ),
      ChatMessage(sender: 'Alex', isUser: true, text: 'My offer just arrived.'),
    ];
    for (final group in [false, true]) {
      final window = recentExchangeThroughLastUser(scene, group: group);
      expect(window, isNot(contains('sailed')));
      expect(window, contains('I have news.'));
      expect(window, endsWith('Alex: My offer just arrived.'));
    }
    expect(recentExchange(scene), isNot(contains('sailed')));
    expect(recentExchange(scene), contains('I have news.'));
    expect(
      scene[2].toPromptHistoryLine(),
      '[Rae dreamed: We sailed to the moon.]',
    );
    expect(scene, hasLength(4));
  });

  test('a contrast keeps its meaning with a contracted first person', () {
    const loss = MoodState(label: 'wistful', intensity: 'moderate');
    InnerLife read(String clause) => const InnerLife.empty().advance(
      MoodState.neutral,
      loss,
      'Sunday mornings gone, but $clause',
    );
    for (final form in ['I am', "I'm", 'I’m']) {
      expect(read('$form proud of them').cue?.label, 'pride');
      expect(read('$form not proud of them').feelings, isEmpty);
    }
    expect(read('they are proud of me').feelings, isEmpty);
    expect(read('I remain proud of them').cue?.label, 'pride');
    expect(read('I still feel thrilled for them').cue?.label, 'excitement');
  });

  test('strength changes must describe the feeling itself', () {
    const lead = MoodState(label: 'content', intensity: 'moderate');
    InnerLife read(String why) =>
        const InnerLife.empty().advance(MoodState.neutral, lead, why);
    expect(
      read('They turned a worry into something growing').feelings,
      isEmpty,
    );
    expect(read('Growing plants took my mind off the worry').cue, isNull);
    expect(read('Growing worry about the garden').cue?.label, 'nervousness');
    expect(read('My worry is growing').cue?.label, 'nervousness');
    final old = read('Hidden worry about the garden');
    final next = old.advance(
      lead,
      lead,
      'Hidden worry about the growing garden',
    );
    expect(next.feelings.single.level, old.feelings.single.level);
    expect(next.cue, isNull);
  });

  test(
    'the current group decision is distinct from older plans and other voices',
    () {
      final scene = [
        ChatMessage(sender: 'Sam', isUser: true, text: 'I may move.'),
        ChatMessage(sender: 'Lee', isUser: false, text: 'I am moving.'),
        ChatMessage(
          sender: 'Sam',
          isUser: true,
          text: 'I asked to work locally instead.',
        ),
        ChatMessage(sender: 'Kim', isUser: false, text: 'Already answered.'),
      ];
      for (final take in [4, 6]) {
        final window = recentExchangeThroughLastUser(
          scene,
          take: take,
          group: true,
        );
        expect(window, endsWith('Sam: I asked to work locally instead.'));
        expect(window, isNot(contains('Already answered')));
        expect(
          window.indexOf('Latest user turn'),
          greaterThan(window.indexOf('Lee:')),
        );
        expect(
          recentExchangeThroughLastUser(scene, take: take),
          recentExchange(scene.take(3).toList(), take: take),
        );
        final older = List.filled(take, scene.first);
        final longer = recentExchangeThroughLastUser(
          [...older, ...scene],
          take: take,
          group: true,
        );
        expect(longer, contains('current character only'));
        expect(longer, endsWith('Sam: I asked to work locally instead.'));
      }
    },
  );

  test(
    'the earlier subject of a follow-up survives until a related resolution',
    () {
      const sad = MoodState(
        label: 'wistful',
        intensity: 'strong',
        cause: 'The Sunday mornings we shared are gone',
      );
      final followUp = sad.copyWith(
        cause: 'They ask what hurts the most and I cannot lie',
      );
      const comfort = MoodState(label: 'tender', intensity: 'moderate');
      const relief = MoodState(label: 'relieved', intensity: 'strong');
      final remembered = InnerLife.carrySource(followUp, [followUp, sad]);
      final life = const InnerLife.empty().advance(
        remembered,
        comfort,
        'They offered tea',
      );
      expect(life.feelings.single.why, sad.cause);
      expect(
        life
            .advance(comfort, relief, 'Fear of losing our Sundays vanished')
            .feelings,
        isEmpty,
      );
      expect(
        life
            .advance(comfort, relief, 'Fear of missing the train vanished')
            .feelings,
        isNotEmpty,
      );
      expect(InnerLife.carrySource(followUp, [comfort, sad]), followUp);
      expect(
        InnerLife.carrySource(followUp, [followUp, comfort, sad]),
        followUp,
      );
    },
  );
  test(
    'quiet follow-ups keep a complete cause from the same stretch of mood',
    () {
      const first = MoodState(
        label: 'wistful',
        intensity: 'strong',
        cause: 'Our Sunday breakfasts would end',
      );
      final later = first.copyWith(
        cause: 'They chose to sit with me in the silence',
      );
      final sequence = [later, later, first, MoodState.neutral];
      expect(InnerLife.carrySource(later, sequence).cause, first.cause);
      expect(
        InnerLife.carrySource(later, [later, MoodState.neutral, first]),
        later,
      );
      final newTopic = first.copyWith(cause: 'My sister is ill');
      expect(InnerLife.carrySource(newTopic, [newTopic, first]), newTopic);
    },
  );

  test('overwhelmed by good news must not manufacture a fear', () {
    const joy = MoodState(
      label: 'grateful',
      intensity: 'strong',
      cause: 'our home is safe',
    );
    const tears = MoodState(
      label: 'overwhelmed',
      intensity: 'strong',
      cause: 'the contract is signed and we are safe',
    );
    final first = const InnerLife.empty().advance(joy, tears, tears.cause);
    expect(first.feelings, isEmpty);
    expect(first.advance(tears, joy, joy.cause).feelings, isEmpty);
  });

  test(
    'a repeated source survives brief reactions until the subject is safe',
    () {
      const loss = MoodState(
        label: 'wistful',
        intensity: 'strong',
        cause: 'Saturday walks gone, and I feel so alone here now',
      );
      final quiet = loss.copyWith(cause: 'They gave me a moment of silence');
      final care = loss.copyWith(cause: 'They stayed with me');
      final source = InnerLife.carrySource(care, [care, quiet, loss, loss]);
      const warmth = MoodState(label: 'tender', intensity: 'moderate');
      const relief = MoodState(label: 'relieved', intensity: 'strong');
      final pair = const InnerLife.empty().advance(
        source,
        warmth,
        'They understood',
      );
      expect(pair.feelings.single.why, 'Saturday walks gone');
      expect(
        pair
            .advance(
              warmth,
              relief,
              'The fear vanished',
              scene: 'The dog is safe.',
            )
            .feelings,
        isNotEmpty,
      );
      expect(
        pair
            .advance(
              warmth,
              relief,
              'The fear vanished',
              scene: 'Our Saturday walks are safe.',
            )
            .feelings,
        isEmpty,
      );
      expect(
        pair
            .advance(
              warmth,
              relief,
              'The fear vanished',
              scene: 'Our Saturday walks are not safe.',
            )
            .feelings,
        isNotEmpty,
      );
    },
  );

  test('losing time together is different from losing pride', () {
    const proud = MoodState(
      label: 'proud',
      intensity: 'strong',
      cause: 'their achievement',
    );
    const loss = MoodState(label: 'wistful', intensity: 'strong');
    InnerLife read(String why) =>
        const InnerLife.empty().advance(proud, loss, why);
    expect(read('Our mornings are gone').cue?.label, 'pride');
    expect(read('My pride is gone').feelings, isEmpty);
    expect(read('My pride has vanished').feelings, isEmpty);
  });

  test('long turns use the remaining token budget after memory retrieval', () {
    final turn = GenTurn(
      mode: GenerationMode.normal,
      guestSpeaker: null,
      epoch: 1,
      autonomous: false,
      directUserSend: true,
    )..historyBudget = 2000;
    final window = (
      history: 'hello ' * 600,
      latestTurn: 'yes',
      droppedCount: 0,
      tokenCount: 610,
    );
    turn.useHistory(window);
    expect(turn.hasRoomForInnerCue, isTrue);
    turn.useHistory(window, memoryTokens: 1300);
    expect(turn.hasRoomForInnerCue, isFalse);
    expect(turn.history, window.history);
    expect(turn.latestTurn, window.latestTurn);
  });

  test('selection, queue and regen keep the correct avatarless member', () {
    final a = CharacterCard(name: 'Mira', dbId: 'first', imagePath: '');
    final b = CharacterCard(name: 'Theo', dbId: 'second', imagePath: '');
    final mgr = GroupTurnManager()
      ..enterGroup(
        GroupChat(id: 'g', name: 'Crew', turnOrder: TurnOrder.roundRobin),
        [a, b],
      );
    addTearDown(mgr.dispose);
    mgr.setNextSpeaker(b);
    expect(mgr.nextSpeaker, same(b));
    expect(mgr.pickNextSpeaker(), same(b));
    expect(mgr.nextSpeaker, same(a));
    mgr.queueSpeaker(b);
    final held = mgr.rotation;
    mgr.clearQueuedSpeaker();
    mgr.restoreRotation(held);
    expect(mgr.pickNextSpeaker(), same(b));
    mgr.beginRegeneration(b);
    expect(mgr.nextSpeaker, same(b));
    mgr.endRegeneration();
    expect(mgr.nextSpeaker, same(a));
    mgr.advanceAfterRegeneration(a);
    expect(mgr.nextSpeaker, same(b));
  });

  test('relief can end a specific threat without restating the feeling', () {
    const lead = MoodState(label: 'proud', intensity: 'strong');
    final worry = const InnerLife.empty().advance(
      MoodState.neutral,
      lead,
      'Privately afraid of separation',
    );
    const relief = MoodState(label: 'relieved', intensity: 'strong');
    expect(
      worry.advance(lead, relief, 'Threat of separation vanished').feelings,
      isEmpty,
    );
    expect(
      worry
          .advance(
            lead,
            relief,
            'Threat of flooding vanished',
            scene: 'We spoke about separation.',
          )
          .feelings,
      isNotEmpty,
    );
    expect(
      worry
          .advance(lead, relief, 'I am no longer hiding fear of separation')
          .feelings
          .single
          .open,
      isTrue,
    );
    expect(
      worry
          .advance(lead, relief, 'Fear of separation has not gone away')
          .feelings,
      isNotEmpty,
    );
  });

  test('reassurance can soften the lead without settling the concern', () {
    const worry = MoodState(
      label: 'apprehensive',
      intensity: 'strong',
      cause: 'Losing Sunday breakfasts together',
    );
    const comfort = MoodState(
      label: 'reassured',
      intensity: 'moderate',
      cause: 'An offer of tea',
    );
    final lingering = const InnerLife.empty().advance(
      worry,
      comfort,
      comfort.cause,
    );
    expect(lingering.feelings.single.label, 'nervousness');
    expect(lingering.replyCue(group: true), contains('unspoken'));
    expect(
      lingering.advance(comfort, comfort, 'Sharing a cup of tea').cue,
      isNull,
    );
    expect(
      const InnerLife.empty()
          .advance(worry, comfort, 'Fear of separation has lifted')
          .feelings,
      isEmpty,
    );
  });

  test('a strong prior feeling survives a reversal to wounded', () {
    const previous = MoodState(
      label: 'proud',
      intensity: 'strong',
      cause: 'a shared success',
    );
    const lead = MoodState(
      label: 'wounded',
      intensity: 'strong',
      cause: 'the cost of moving',
    );
    final next = const InnerLife.empty().advance(previous, lead, lead.cause);
    expect(next.feelings.single.label, 'pride');
    expect(next.cue?.open, false);
    expect(lead.label, 'wounded');
  });
}
