// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Director Mode keeps Afterglow alive for each directed speaker: a pre-gen
// desire judge scores Lust/Heat from the scene (the user is off stage), the
// body line reaches the reply prompt, and bond/trust/mood stay held through
// regen, swipe and delete. Proven red: reverting the `_liveStateEnabled` nsfw
// injection removes the Body line; reverting the direct turn's desire judge
// leaves Lust/Heat at 0; reverting the directing guard in the rewind paths
// pulls held affection/trust/emotion/fixation back from an old stamp;
// dropping the post-await switch check lands Lust after Afterglow was turned
// off while the judge was out; dropping the save into the member store makes
// the post-gen reload wipe the judged Lust.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/web/facade/chat/chat_message_chips.dart';

import '../../helpers/reprocess_needs_harness.dart';

class _DirectorAfterglowLlm extends RecordingLlm {
  final List<String> desirePrompts = [];
  final List<String> replyPrompts = [];
  final List<String> normalPrompts = [];
  final List<String> climaxPrompts = [];

  String desireReply =
      '{"arousal_delta": 20, "arousal_reason": "The touch lingered.", "contact": "teasing"}';
  String normalEmotionReply =
      '{"emotion":"neutral","emotion_intensity":"mild","emotion_cause":"none",'
      '"emotion_change":"held","arousal_delta":12,'
      '"arousal_reason":"Warmth landed.","contact":"none"}';
  String climaxReply =
      '{"is_climax": false, "refractory_turns": 0, "user_climaxed": false}';
  String? todayLine;

  Completer<void>? holdDesire;
  final Completer<void> desireEntered = Completer<void>();

  int get desireCalls => desirePrompts.length;

  @override
  Stream<String> generateStream(GenerationParams params) async* {
    final p = params.prompt;
    if (params.systemPrompt != null) {
      replyPrompts.add('${params.systemPrompt}\n$p');
      yield mouth;
      return;
    }
    if (p.contains('private body-awareness') && p.contains('arousal_delta')) {
      desirePrompts.add(p);
      if (!desireEntered.isCompleted) desireEntered.complete();
      final hold = holdDesire;
      if (hold != null) await hold.future;
      yield desireReply;
      return;
    }
    if (p.contains('Name what') && p.contains('"arousal_delta"')) {
      normalPrompts.add(p);
      yield normalEmotionReply;
      return;
    }
    if (p.contains('CLIMAX DETECTION') && p.contains('"is_climax"')) {
      climaxPrompts.add(p);
      yield climaxReply;
      return;
    }
    if (p.contains('minutes_elapsed')) {
      final today = todayLine == null ? '' : ', "today_sentence": "$todayLine"';
      yield '{"minutes_elapsed": 5, "new_day": false$today}';
      return;
    }
    yield* super.generateStream(params);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupReprocessPathProviderMock();

  late ReprocessHarness h;
  late _DirectorAfterglowLlm llm;

  setUp(() async {
    h = ReprocessHarness();
    await h.boot();
    llm = _DirectorAfterglowLlm();
    h.llm = llm;
    h.chat.testLlmServiceOverride = llm;
  });

  tearDown(() => h.dispose());

  CharacterCard member(String name) =>
      h.chat.groupCharacters.firstWhere((c) => c.name == name);

  String idOf(CharacterCard card) => h.chat.characterIdFor(card);

  int heatOf(CharacterCard card) =>
      h.chat.entryDoor.reads.getHeatForGroupCharacter(card);

  Future<void> directingGroup() async {
    await h.groupWithTwoReplies(aOff: const []);
    await h.storage.realismSettings.setAdultThemesEnabled(true);
    await h.storage.realismSettings.setNsfwCooldownDefault(true);
    h.chat.setObserverMode(true);
    await h.settleTurn();
  }

  Future<ChatMessage> directTurn(CharacterCard speaker, String note) async {
    h.chat.setNextCharacter(speaker);
    await h.chat.sendMessage(note);
    await h.settleTurn();
    return h.chat.messages.last;
  }

  test('a directed turn judges the speaker\'s Lust and Heat, sends the body '
      'line, and leaves bond, trust and mood held', () async {
    await directingGroup();
    final ayla = member('Ayla');
    final bram = member('Bram');
    final held = h.chat.realism.groups.memberForWrite(idOf(ayla));
    held.emotion = 'wistful';
    held.emotionIntensity = 'moderate';
    held.emotionCause = 'the quiet room';
    final before = Map<String, dynamic>.from(
      h.chat.getRealismStateForGroupCharacter(ayla)!,
    );

    final reply = await directTurn(
      ayla,
      'Her sleeve brushes Bram\'s wrist and she shivers.',
    );

    expect(reply.sender, 'Ayla');
    expect(llm.desirePrompts, hasLength(1));
    expect(
      llm.normalPrompts,
      isEmpty,
      reason: 'normal scoring is held while directing',
    );
    expect(llm.desirePrompts.single, contains('off stage'));
    expect(llm.desirePrompts.single, contains('"arousal_delta"'));
    expect(
      llm.desirePrompts.single,
      contains('Her sleeve brushes Bram\'s wrist'),
      reason: 'the director note is the scene the desire judge sees',
    );

    expect(h.chat.getArousalForGroupCharacter(ayla), 20);
    expect(
      heatOf(ayla),
      4,
      reason: 'teasing contact at Lust 20 warms 4 points',
    );
    expect(h.chat.getArousalForGroupCharacter(bram), 0);
    expect(heatOf(bram), 0);

    final after = h.chat.getRealismStateForGroupCharacter(ayla)!;
    expect(after['affection'], before['affection']);
    expect(after['trust'], before['trust']);
    expect(after['emotion'], before['emotion']);

    expect(reply.activeMetadata?['arousal_delta'], 20);
    expect(reply.activeMetadata?['heat_delta'], 4);
    expect(reply.activeMetadata?['arousal_reason'], 'The touch lingered.');
    expect(reply.activeMetadata?['emotion_label'], 'wistful');
    expect(reply.activeMetadata?['emotion_cause'], 'the quiet room');
    expect(reply.activeMetadata?['realism_state'], isA<Map>());
    final webChips = webMessageChips(
      h.chat,
      reply.activeMetadata,
      h.chat.messages.length - 1,
    );
    expect(webChips?['emotionLabel'], 'wistful');
    expect(webChips?['arousalDelta'], 20);
    expect(webChips?['bondDelta'], isNull);
    expect(webChips?['trustDelta'], isNull);
    expect(reply.activeMetadata?['bond_delta'], isNull);

    final prompt = llm.replyPrompts.last;
    expect(prompt, contains('Body: Ayla is noticeably aroused'));
    expect(prompt, contains('Body: Ayla is just getting started'));
    expect(prompt, isNot(contains('Body: Bram')));
    expect(prompt, isNot(contains('{{user}}')));
  });

  test('the daily planner journaling in Director Mode does not overwrite '
      'the held mood with content', () async {
    await directingGroup();
    await h.storage.realismSettings.setPlannerEnabled(true);
    await h.storage.realismSettings.setPassageOfTimeDefault(true);
    final ayla = member('Ayla');
    final held = h.chat.realism.groups.memberForWrite(idOf(ayla));
    held.emotion = 'wistful';
    held.emotionIntensity = 'moderate';
    held.emotionCause = 'the quiet room';

    llm.todayLine = 'Sweep the porch before dusk.';
    await directTurn(ayla, 'Ayla picks up the broom.');
    expect(h.chat.todaySentence, 'Sweep the porch before dusk.');

    llm.todayLine = 'Fix the porch swing before supper.';
    final reply = await directTurn(ayla, 'Ayla sets the broom down.');
    expect(h.chat.todaySentence, 'Fix the porch swing before supper.');
    expect(
      held.emotion,
      'wistful',
      reason: 'completing a today line must not nudge held mood to content',
    );
    expect(reply.activeMetadata?['emotion_label'], 'wistful');
  });

  test('the directed desire judge obeys the Afterglow switches', () async {
    await directingGroup();
    final ayla = member('Ayla');

    await h.chat.setMemberAfterglowSwitch(idOf(ayla), false);
    final offMember = await directTurn(ayla, 'Warm fingers trace her jaw.');
    expect(llm.desireCalls, 0, reason: 'member Afterglow off: no judge');
    expect(h.chat.getArousalForGroupCharacter(ayla), 0);
    expect(offMember.activeMetadata?['arousal_delta'], isNull);
    expect(llm.replyPrompts.last, isNot(contains('Body: Ayla')));

    await h.chat.setMemberAfterglowSwitch(idOf(ayla), true);
    await h.storage.realismSettings.setNsfwCooldownDefault(false);
    final offPorch = await directTurn(ayla, 'Warm fingers trace her jaw.');
    expect(llm.desireCalls, 0, reason: 'Porch Life Afterglow off: no judge');
    expect(h.chat.getArousalForGroupCharacter(ayla), 0);
    expect(offPorch.activeMetadata?['arousal_delta'], isNull);
    expect(llm.replyPrompts.last, isNot(contains('Body: Ayla')));

    await h.storage.realismSettings.setNsfwCooldownDefault(true);
    llm.holdDesire = Completer<void>();
    final pendingTurn = directTurn(ayla, 'Her hand finds his.');
    await llm.desireEntered.future;
    await h.chat.setMemberAfterglowSwitch(idOf(ayla), false);
    llm.holdDesire!.complete();
    final late = await pendingTurn;
    expect(
      llm.desireCalls,
      1,
      reason: 'the judge was out when the switch flipped',
    );
    expect(h.chat.getArousalForGroupCharacter(ayla), 0);
    expect(late.activeMetadata?['arousal_delta'], isNull);
    expect(llm.replyPrompts.last, isNot(contains('Body: Ayla')));
  });

  test('regenerating a directed reply rewinds Lust and Heat, never the held '
      'bond and trust, then scores again', () async {
    await directingGroup();
    final ayla = member('Ayla');
    final first = await directTurn(ayla, 'Her sleeve brushes Bram\'s wrist.');
    expect(first.activeMetadata?['arousal_delta'], 20);
    expect(h.chat.getArousalForGroupCharacter(ayla), 20);
    expect(heatOf(ayla), 4);

    // Held fields the rejected reply's stamp must not pull back.
    final stored = h.chat.realism.groups.memberForWrite(idOf(ayla));
    stored.affection = 77;
    stored.trust = 33;
    stored.emotion = 'wistful';
    stored.emotionIntensity = 'strong';
    stored.fixation = 'the sleeve';
    llm.desireReply =
        '{"arousal_delta": 5, "arousal_reason": "Still thinking about it.", "contact": "none"}';

    await h.chat.regenerateLastMessage();
    await h.settleTurn();

    expect(llm.desirePrompts, hasLength(2));
    final regenerated = h.chat.messages.last;
    expect(regenerated.sender, 'Ayla');
    expect(regenerated.activeMetadata?['arousal_delta'], 5);
    expect(
      h.chat.getArousalForGroupCharacter(ayla),
      5,
      reason: 'rewind to 0 then apply +5, not 20 + 5',
    );
    expect(heatOf(ayla), 0);
    expect(stored.affection, 77);
    expect(stored.trust, 33);
    expect(stored.emotion, 'wistful');
    expect(stored.emotionIntensity, 'strong');
    expect(stored.fixation, 'the sleeve');

    // Swiping back to the older directed variant restores that variant's
    // Lust/Heat, never the held feelings.
    h.chat.nsfwService.setArousalLevel(70);
    await h.chat.swipeMessage(h.chat.messages.length - 1, -1);
    await h.settleTurn();
    expect(h.chat.messages.last.swipeIndex, 0);
    expect(h.chat.getArousalForGroupCharacter(ayla), 20);
    expect(heatOf(ayla), 4);
    expect(stored.affection, 77);
    expect(stored.trust, 33);
    expect(stored.emotion, 'wistful');
    expect(stored.fixation, 'the sleeve');
  });

  test('deleting a directed reply rewinds Lust/Heat and keeps held bond and '
      'trust', () async {
    await directingGroup();
    final ayla = member('Ayla');
    final needsBefore = h.chat.getNeedsForGroupCharacter(ayla);
    await directTurn(ayla, 'Her sleeve brushes Bram\'s wrist.');
    expect(h.chat.getArousalForGroupCharacter(ayla), 20);

    final stored = h.chat.realism.groups.memberForWrite(idOf(ayla));
    stored.affection = 77;
    stored.trust = 33;
    stored.emotion = 'wistful';
    stored.fixation = 'the sleeve';
    await h.chat.deleteMessage(h.chat.messages.length - 1);
    await h.settleTurn();

    expect(h.chat.getArousalForGroupCharacter(ayla), 0);
    expect(heatOf(ayla), 0);
    expect(h.chat.getNeedsForGroupCharacter(ayla), needsBefore);
    expect(stored.affection, 77);
    expect(stored.trust, 33);
    expect(stored.emotion, 'wistful');
    expect(stored.fixation, 'the sleeve');
  });

  test('Continue in Director Mode does not score desire again or tick Lust '
      'twice', () async {
    await directingGroup();
    final ayla = member('Ayla');
    await directTurn(ayla, 'Her sleeve brushes Bram\'s wrist.');
    expect(llm.desirePrompts, hasLength(1));
    expect(h.chat.getArousalForGroupCharacter(ayla), 20);

    await h.chat.continueGeneration();
    await h.settleTurn();

    expect(llm.desirePrompts, hasLength(1));
    expect(h.chat.getArousalForGroupCharacter(ayla), 20);
    expect(heatOf(ayla), 4);
  });

  test('a directed climax opens recovery, and deleting the reply rewinds '
      'recovery while held feelings stay put', () async {
    await directingGroup();
    final ayla = member('Ayla');
    llm.climaxReply =
        '{"is_climax": true, "refractory_turns": 3, "user_climaxed": false}';

    final reply = await directTurn(ayla, 'The scene tips her over the edge.');

    expect(reply.sender, 'Ayla');
    expect(reply.activeMetadata?['climax_triggered'], isTrue);
    expect(llm.climaxPrompts, hasLength(1));
    final cooling = h.chat.entryDoor.reads.getRefractoryForGroupCharacter(ayla);
    expect(cooling.minutes, greaterThan(0));
    final stored = h.chat.realism.groups.memberForWrite(idOf(ayla));
    expect(stored.refractory.minutes, greaterThan(0));
    stored.affection = 77;
    stored.trust = 33;
    stored.emotion = 'wistful';
    stored.fixation = 'the sleeve';

    await h.chat.deleteMessage(h.chat.messages.length - 1);
    await h.settleTurn();

    expect(
      h.chat.entryDoor.reads.getRefractoryForGroupCharacter(ayla).minutes,
      0,
      reason: 'deleting the directed reply rewinds recovery',
    );
    expect(h.chat.getArousalForGroupCharacter(ayla), 0);
    expect(heatOf(ayla), 0);
    expect(stored.affection, 77);
    expect(stored.trust, 33);
    expect(stored.emotion, 'wistful');
    expect(stored.fixation, 'the sleeve');
  });

  test('/director off hands scoring back to the normal arousal eval', () async {
    await directingGroup();
    final ayla = member('Ayla');
    await directTurn(ayla, 'Her sleeve brushes Bram\'s wrist.');
    expect(llm.desireCalls, 1);

    await h.chat.sendMessage('/director off');
    await h.settleTurn();
    expect(h.chat.observerMode, isFalse);
    final directedCalls = llm.desireCalls;
    final normalBefore = llm.normalPrompts.length;
    final before = h.chat.getArousalForGroupCharacter(ayla);

    h.chat.setNextCharacter(ayla);
    await h.chat.sendMessage('She looks up at you.');
    await h.settleTurn();

    expect(
      llm.desireCalls,
      directedCalls,
      reason: 'no desire judge after leaving Director Mode',
    );
    expect(llm.normalPrompts.length, greaterThan(normalBefore));
    expect(h.chat.getArousalForGroupCharacter(ayla), before + 12);
  });

  test(
    'judged Lust, Heat and recovery survive saving and reopening the chat',
    () async {
      await directingGroup();
      final ayla = member('Ayla');
      final reply = await directTurn(ayla, 'Her sleeve brushes Bram\'s wrist.');
      expect(reply.activeMetadata?['arousal_delta'], 20);
      final sessionId = h.chat.currentSessionId!;

      await h.chat.startNewChat();
      await h.settleTurn();
      await h.chat.loadSession(sessionId);
      await h.settleTurn();

      final reopened = member('Ayla');
      expect(h.chat.observerMode, isTrue);
      expect(h.chat.getArousalForGroupCharacter(reopened), 20);
      expect(heatOf(reopened), 4);
      expect(
        llm.desirePrompts,
        hasLength(1),
        reason: 'reopening does not re-run the judge',
      );
    },
  );
}
