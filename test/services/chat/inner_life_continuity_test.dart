// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/doors/turn/gen_turn.dart';
import 'package:front_porch_ai/services/chat/inner_life.dart';
import 'package:front_porch_ai/services/chat/mood_physics.dart';
import 'package:front_porch_ai/services/chat/llm_eval_engine/eval_window.dart';
import 'package:front_porch_ai/services/group_turn_manager.dart';

InnerLife quietReadings(InnerLife life, int count) {
  for (var i = 0; i < count; i++) {
    life = InnerLife.read(life.encoded)
        .advance(MoodState.neutral, MoodState.neutral, 'An ordinary breakfast');
  }
  return life;
}

void main() {
  group('evidence and slot transitions', () {
    const lead = MoodState(label: 'pride', intensity: 'strong');
    const relief = MoodState(label: 'relief', intensity: 'moderate');
    InnerLife start(String cause) =>
        const InnerLife.empty().advance(MoodState.neutral, lead, cause);
    test('possessives do not turn ordinary losses into separation', () {
      for (final cause in [
        'Hiding fear of losing her job',
        'Proud but afraid of losing her keys',
        "Hidden fear of losing my wife's ring",
        'Hidden fear of my old childhood friend losing her job',
        'Proud but afraid of my old childhood friend losing her job',
      ]) {
        final worry = start(cause);
        expect(worry.feelings.single.unresolved, isFalse, reason: cause);
        expect(worry.days(2).feelings, isEmpty);
      }
      expect(
        start('Proud but afraid of losing her').days(90).feelings,
        hasLength(1),
      );
    });
    test('relief needs a definite resolution of the same concern', () {
      final worry = start('Hidden fear of losing my wife to cancer');
      for (final cause in [
        "My coworker's move was cancelled",
        'The move was cancelled',
        'Fear of losing my friend vanished',
        'Fear of losing my wife vanished?',
        'If fear of losing my wife vanished',
        'Fear of losing my wife gone in dreams',
        'Fear of losing my wife persists, fear of flying vanished',
      ]) {
        expect(
          worry.advance(lead, relief, cause).feelings,
          hasLength(1),
          reason: cause,
        );
      }
      expect(
        worry.advance(lead, relief, 'Fear of losing my wife vanished').feelings,
        isEmpty,
      );
      final separation = start('Hidden fear of separation');
      for (final cause in [
        'Fear of separation gone?',
        'Fear of separation may have vanished',
        'Their fear of separation vanished',
        'If the fear of separation vanished',
        "My coworker's move was cancelled",
      ]) {
        expect(
          separation.advance(lead, relief, cause).feelings,
          hasLength(1),
          reason: cause,
        );
      }
      expect(
        separation
            .advance(lead, relief, 'Fear of separation vanished')
            .feelings,
        isEmpty,
      );
      final leaving = start('Hidden fear of him leaving');
      expect(
        start('Hidden fear of her leaving').days(30).feelings,
        hasLength(1),
      );
      expect(
        leaving.advance(lead, relief, 'Fear of her leaving vanished').feelings,
        hasLength(1),
      );
      expect(
        leaving.advance(lead, relief, 'Fear of him leaving vanished').feelings,
        isEmpty,
      );
    });
    test('a new subject replaces an expiring slot', () {
      var old = start('Hiding embarrassment at the reception');
      old = old.advance(lead, lead, 'Hiding grief about the funeral');
      old = old.advance(lead, lead, 'Tea');
      old = old.advance(lead, lead, 'Tea');
      expect(old.feelings, hasLength(2));
      final now = old.advance(lead, lead, 'Hiding fear of separation');
      expect(now.feelings.map((e) => e.label), contains('fear'));
      final easing = old.advance(
        lead,
        lead,
        'Easing embarrassment at the reception',
      );
      expect(easing.feelings.single.label, 'grief');
    });
    test('an ordinary fear cannot block a new unresolved one', () {
      final old = start('Hiding fear of flying');
      expect(old.feelings.single.unresolved, isFalse);
      final next = old.advance(lead, lead, 'Hiding fear of losing my wife');
      expect(next.days(3).feelings.any((f) => f.unresolved), isTrue);
    });
  });

  test('lifetime follows the subject independently of initial strength', () {
    for (final (cause, turns) in [
      ('Hidden embarrassment over spilled tea', 4),
      ('Hidden disappointment over cold soup', 10),
      ('Hidden pride in the promotion', 18),
      ('Hidden excitement about the festival', 18),
      ('Hidden jealousy of a rival', 30),
      ('Hidden insecurity about the audition', 30),
      ('Hidden grief over the funeral', 84),
      ('Hidden heartbreak over the breakup', 84),
    ]) {
      for (final strength in ['mild', 'strong']) {
        final life = const InnerLife.empty().advance(
          MoodState.neutral,
          MoodState(label: 'surprise', intensity: strength),
          cause,
        );
        expect(life.feelings, hasLength(1), reason: cause);
        expect(life.feelings.single.level, strength == 'mild' ? 1 : 2);
        final last = quietReadings(life, turns - 1);
        expect(last.feelings, hasLength(1), reason: cause);
        expect(quietReadings(last, 1).feelings, isEmpty, reason: cause);
      }
    }
  });

  test('a return to a specific topic can cue one quiet feeling without renewing it', () {
    const held = MoodState(label: 'sadness', intensity: 'moderate');
    final old = quietReadings(
      const InnerLife.empty().advance(
        MoodState.neutral,
        held,
        'Hidden pride in the promotion',
      ),
      15,
    );
    const accepted =
        '{"emotion":"sadness","emotion_intensity":"moderate",'
        '"emotion_cause":"Thinking it over"}';
    final recalled = old.accept(
      held,
      held,
      accepted,
      scene: 'My promotion came through.',
    );
    expect(recalled.cue?.label, 'pride');
    expect(recalled.cue?.level, 1);
    expect(quietReadings(recalled, 2).feelings, isEmpty);
    expect(old.advance(held, held, 'Hidden behind the curtain').cue, isNull);
    expect(old.accept(held, held, '{}', scene: 'My promotion').cue, isNull);
    expect(
      const InnerLife.empty()
          .accept(held, held, accepted, scene: 'My promotion')
          .feelings,
      isEmpty,
    );
  });

  test('an unresolved separation occupies one slot and a cancelled move can resolve it', () {
    const calm = MoodState(label: 'calm', intensity: 'mild');
    const previous = MoodState(
      label: 'nervousness',
      intensity: 'mild',
      cause: 'Moving across the country',
    );
    const relief = MoodState(label: 'relief', intensity: 'strong');
    final concern = const InnerLife.empty().advance(
      previous,
      calm,
      'A warm cup of tea',
    );
    expect(concern.days(20).feelings.single.level, 1);
    final again = concern.advance(calm, calm, 'Hidden fear of separation');
    expect(again.feelings, hasLength(1));
    expect(
      again.advance(calm, relief, 'The move was not cancelled').feelings,
      isNotEmpty,
    );
    expect(
      again.advance(calm, relief, 'The move was cancelled').feelings,
      isEmpty,
    );
    expect(
      again.advance(calm, relief, 'My meeting was cancelled').feelings,
      isNotEmpty,
    );
  });

  test('a persistent concern can be quiet, lead, recur and resolve', () {
    const happy = MoodState(label: 'pride', intensity: 'strong');
    const scared = MoodState(label: 'fear', intensity: 'moderate');
    const relief = MoodState(label: 'relief', intensity: 'strong');
    final first = const InnerLife.empty().advance(
      MoodState.neutral,
      happy,
      'Proud but scared of losing him',
    );
    final old = quietReadings(first.days(30), 120);
    expect(old.feelings.single.level, 1);
    expect(old.cue, isNull);
    final lead = old.advance(happy, scared, 'The move is tomorrow');
    expect(
      lead.withoutLead('fear').feelings.where((f) => f.label == 'fear'),
      isEmpty,
    );
    expect(lead.cue?.label, isNot('fear'));
    final quiet = quietReadings(lead, 20);
    expect(quiet.feelings.single.label, 'fear');
    expect(quiet.cue, isNull);
    final recall = quiet.advance(
      scared,
      happy,
      'Discussing the move across the country',
    );
    expect(recall.cue?.label, 'fear');
    expect(recall.replyCue(group: true), contains('unspoken'));
    expect(recall.replyCue(group: false), isNot(contains('losing him')));
    expect(
      recall
          .advance(happy, happy, 'Discussing the move across the country')
          .cue,
      isNull,
    );
    expect(
      recall.advance(happy, relief, 'Fear of flying vanished').feelings,
      isNotEmpty,
    );
    expect(
      recall.advance(happy, relief, 'Fear of losing him vanished').feelings,
      isEmpty,
    );
    final mundane = const InnerLife.empty().advance(
      MoodState.neutral,
      happy,
      'Hidden fear of losing my keys',
    );
    expect(mundane.feelings.single.label, 'fear');
    expect(mundane.days(30).feelings, isEmpty);
    for (final loss in ['her', 'someone', 'our time together']) {
      final worry = const InnerLife.empty().advance(
        MoodState.neutral,
        happy,
        'Hiding fear of losing $loss',
      );
      expect(worry.days(30).feelings, hasLength(1), reason: loss);
    }
    expect(
      old
          .advance(
            happy,
            relief,
            'Fear of flying vanished',
            scene: 'We discussed separation.',
          )
          .feelings,
      isNotEmpty,
    );
    expect(
      old.advance(happy, relief, 'The move was cancelled?').feelings,
      isNotEmpty,
    );
    expect(
      old
          .advance(happy, happy, 'Her hidden fear of losing him')
          .feelings
          .single
          .open,
      isFalse,
    );
    expect(
      const InnerLife.empty()
          .advance(MoodState.neutral, happy, 'Her hidden fear of losing him')
          .feelings,
      isEmpty,
    );
  });

  test(
    'a milder reaction does not restart the lifetime, but reinforcement does',
    () {
      const sad = MoodState(label: 'sadness', intensity: 'moderate');
      final life = const InnerLife.empty().advance(
        MoodState.neutral,
        sad,
        'Hidden pride in the promotion',
      );
      final quiet = quietReadings(life, 15);
      expect(quiet.feelings.single.level, 1);
      final fading = quiet.advance(sad, sad, 'Easing pride in the promotion');
      expect(fading.feelings.single.level, 1);
      expect(quietReadings(fading, 2).feelings, isEmpty);
      final stronger = quiet.advance(
        sad,
        sad,
        'Growing pride in the promotion',
      );
      expect(stronger.feelings.single.level, 2);
      expect(quietReadings(stronger, 17).feelings, isNotEmpty);
      expect(quietReadings(stronger, 18).feelings, isEmpty);
    },
  );

  test(
    'legacy quiet counts migrate and story days accumulate across reload',
    () {
      final life = InnerLife.read({
        'v': 1,
        'A': {
          'feeling': 'grief',
          'level': 2,
          'quiet': 3,
          'share': 'private',
          'why': 'missing our old friend',
        },
      });
      expect(quietReadings(life, 1).feelings.single.level, 1);
      final aged = InnerLife.read(life.days(7).encoded);
      expect(aged.days(6).feelings.single.level, 1);
      expect(aged.days(7).feelings, isEmpty);
      expect(aged.cue, isNull);
      for (final key in ['turns', 'days']) {
        final corrupt = {
          'v': 1,
          'A': {...life.feelings.single.json, key: -1},
        };
        expect(InnerLife.read(corrupt).feelings, isEmpty);
      }
    },
  );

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
