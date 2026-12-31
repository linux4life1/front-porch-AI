// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/inner_life.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/utils/group_realism_blobs.dart';

import 'inner_life_corpus.dart';

const soloArc = [
  'I got the fellowship! You helped me through every audition. We did it!',
  'I just read the fine print. I have to move overseas for two years, alone. We would lose our Sunday mornings.',
  'I see you smiling, but what would be hardest about the distance?',
  'Let us sit at the kitchen table a moment. Tea or coffee?',
  'Here is your mug. The rain sounds nice on the window.',
  'I am worried about us too. What would make Sundays feel like ours again?',
  'They called back. The entire fellowship can be done here from home! No move, no separation. Our Sundays are safe.',
  'It is signed and final. I am staying here. How does that feel?',
  'What shall we make for breakfast on Sunday?',
  'I will wash the berries. Could you pass me the blue bowl?',
];
const groupArc = [
  'Our short film won the festival! Both of you made this possible.',
  'They offered me a year directing abroad. You trained me for this, and they want you on the crew too.',
  'There is a catch. I would have to leave home for a year. We would miss our Sunday breakfasts together.',
  'The studio will fund your camera training regardless of my decision. What do you think?',
  'Let us pause for a moment. I put the kettle on. Tea?',
  'There are three mugs on the table. Would you pass the honey?',
  'I asked for a local production instead. I want to keep our home together.',
  'The studio agreed! We can film here. We all keep our jobs and nobody has to move.',
  'The local contract is signed. I am staying home, and we keep every Sunday together. How are you feeling?',
  'What would you like to shoot first here in town?',
  'Let us celebrate with breakfast on Sunday. Pancakes or waffles?',
  'I will bring the fruit. Could you two pick a time?',
];

Future<void> prepareCast(
  ChatService chat,
  AppDatabase db,
  StorageService storage,
) async {
  final cast = {
    'Mira': 'Partner of the user for five years. Proud of their film career, quietly terrified of separation. Loves Sunday breakfasts at home.',
    'Theo': 'Enthusiastic cinematographer and mentor to the user. Dreams of travelling abroad for work. Values the crew and has his own apartment.',
  };
  final blobs = buildGroupRealismBlobs(
    seeds: {
      for (final name in cast.keys) name: defaultGroupMemberRealismSeed(),
    },
    needsEnabled: false,
    timeOfDay: 'evening',
    dayCount: 1,
    storyStartDate: '2026-01-01',
  );
  await db.insertGroup(
    GroupsCompanion.insert(
      id: 'film',
      name: 'Film crew',
      defaultMemberRealismState: Value(blobs.defaultMemberJson),
      baselineRealismState: Value(blobs.baselineJson),
    ),
  );
  for (final e in cast.entries) {
    await db.insertGroupMember(
      GroupMembersCompanion.insert(
        id: e.key,
        groupId: 'film',
        name: e.key,
        description: Value(e.value),
        postHistoryInstructions: const Value(
          'Reply briefly in character. Speak directly in one or two sentences, up to 35 words.',
        ),
        personality: Value(e.value),
        firstMessage: const Value('Any news from the festival?'),
      ),
    );
  }
  await chat.setActiveGroup(
    GroupChat(
      id: 'film',
      name: 'Film crew',
      turnOrder: TurnOrder.roundRobin,
      defaultMemberRealismState: blobs.defaultMemberJson,
      baselineRealismState: blobs.baselineJson,
    ),
    groupRepo: GroupChatRepository(storage, db),
  );
  await chat.setRealismEnabled(true);
  for (final c in chat.groupCharacters) {
    await chat.setMemberNeedsEnabled(chat.characterIdFor(c), false);
  }
}

Future<List<List<String>>> followArc(
  ChatService chat,
  bool group,
  bool enabled,
  List<String> attempts,
  void Function() start,
  String? Function() cue,
  List<String> failures, {
  required String scenario,
  required Set<String> privatePlaceLanes,
  required bool Function(String) replyContains,
}) async {
  final seeded = scenario == 'groupCarry';
  final arc =
      everyday[scenario] ??
      mixed[scenario] ??
      (seeded
          ? groupArc.take(4).toList()
          : group
          ? groupArc
          : soloArc);
  final calls = <List<String>>[];
  final count =
      int.tryParse(Platform.environment['FPAI_INNER_STEPS'] ?? '') ??
      arc.length;
  final members = chat.realism.groups.members;
  if (seeded) {
    // Only the starting memories are seeded. The model supplies every
    // evaluation and reply. The disabled run must keep these memories frozen.
    for (final c in chat.groupCharacters) {
      final mira = c.name == 'Mira';
      chat.realism.groups
          .memberForWrite(chat.characterIdFor(c))
          .innerLife = InnerLife.read({
        'v': 1,
        'A': {
          'feeling': mira ? 'gratitude' : 'fear',
          'why': mira ? 'a handmade birthday present' : 'an upcoming eye exam',
          'share': 'private',
          'level': 2,
          'quiet': 0,
        },
      });
    }
  }
  if (scenario == 'timeJump') {
    chat.realism.mood.inner = InnerLife.read({
      'v': 1,
      'A': {
        'feeling': 'gratitude',
        'why': 'old birthday present',
        'share': 'private',
        'level': 2,
        'quiet': 0,
      },
    });
  }
  final diagnostic = Platform.environment['FPAI_INNER_DIAG'] == '1';
  var offset = 0;
  for (final (i, text) in arc.take(count).indexed) {
    final actor = group ? ['Mira', 'Theo'][i % 2] : 'Partner';
    String? id;
    if (group) {
      final card = chat.groupCharacters.firstWhere((c) => c.name == actor);
      id = chat.characterIdFor(card);
      if (scenario == 'crewAbsent' && i < 2) {
        final absent = chat.groupCharacters.firstWhere((c) => c.name == 'Theo');
        expect(
          await chat.setGroupMemberAway(
            chat.characterIdFor(absent),
            away: i == 0,
          ),
          isTrue,
        );
      }
      chat.setNextCharacter(card);
    }
    final before = {
      for (final e in members.entries) e.key: e.value.innerLife.encoded,
    };
    final prior = group ? before[id] : chat.realism.mood.inner.encoded;
    start();
    final clock = chat.timeService.clock;
    await chat.sendMessage(text);
    while (chat.isTurnBusy) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final msg = chat.messages.last;
    final state = msg.activeMetadata?['realism_state'];
    final stamped = InnerLife.read(state is Map ? state[innerLifeKey] : null);
    final life = group ? members[id]!.innerLife : chat.realism.mood.inner;
    final batch = attempts.skip(offset).toList()..sort();
    offset = attempts.length;
    calls.add(batch);
    final key = '$scenario $actor ${i + 1}';
    final lead = state?['characterEmotion'];
    final hasUser = replyContains(text.split(' /skip ').first);
    final hasLead = lead == 'neutral' ? null : replyContains('Mood: $lead');
    print(
      'ARC ${jsonEncode({
        'case': scenario,
        if (diagnostic) 'user': text,
        'turn': i + 1,
        'actor': msg.sender,
        'enabled': enabled,
        'calls': batch,
        'bond': msg.activeMetadata?['bond_delta'],
        'trust': msg.activeMetadata?['trust_delta'],
        'mood': lead,
        'sentUser': hasUser,
        'sentMood': hasLead,
        'strength': state?['emotionIntensity'],
        'cue': cue(),
        'slots': life.json,
        'before': msg.activeMetadata?[innerBeforeKey],
        if (diagnostic) ...{'cause': state?['emotionCause'], 'reply': msg.displayText},
      })}',
    );
    expect(msg.isUser, isFalse);
    expect(msg.sender, actor);
    expect(msg.displayText.trim(), isNotEmpty);
    if (!hasUser || hasLead == false) {
      failures.add('$key reply input contains user=$hasUser, mood=$hasLead');
    }
    if (state is! Map || state['characterEmotion'] == null) {
      failures.add('$key missing primary');
    }
    // Trust repair routes to separate judges even with One-Shot selected.
    final repair =
        msg.activeMetadata?.containsKey('trust_repair_verdict') == true;
    final judge = repair ? '/report_emotional_state' : '/report_realism';
    if (batch.where((a) => a.endsWith(judge)).length != 1) {
      failures.add('$key missing or repeated $judge');
    }
    // Verify visibility at the request boundary. A model's choice of mood
    // or speculative dialogue belongs in the qualitative review.
    if (scenario == 'crewAbsent' && i == 1 && privatePlaceLanes.isNotEmpty) {
      failures.add('$key missed news in $privatePlaceLanes');
    }
    if (batch.any((a) => a.split('/').length > 2)) {
      failures.add('$key HTTP failure');
    }
    if (life.encoded != stamped.encoded) {
      failures.add('$key state disagrees with stamp');
    }
    if (!enabled && (cue() != null || life.encoded != prior)) {
      failures.add('$key disabled');
    }
    final jumped = scenario == 'timeJump' && i == 1;
    if (jumped) {
      // A long skip lands at the start of the morning. The first reply
      // can take a few minutes, so compare story dates, not whole 24h spans.
      DateTime date(DateTime t) => DateTime.utc(t.year, t.month, t.day);
      expect(date(chat.timeService.clock).difference(date(clock)).inDays, 30);
      expect(
        msg.activeMetadata?['long_skip_minutes'],
        chat.timeService.clock.difference(clock).inMinutes,
      );
      if (enabled &&
          life.feelings.any((f) => f.why == 'old birthday present')) {
        failures.add('Old feeling survived the month');
      }
    }
    if (enabled &&
        InnerLife.read(msg.activeMetadata?[innerBeforeKey]).encoded !=
            (jumped ? null : prior)) {
      failures.add('$key did not start from the last accepted state');
    }
    if (enabled && seeded && i >= 2 && cue() == null) {
      failures.add('$key no cue on second reading');
    }
    if (cue() != null && !life.feelings.any((f) => f.label == cue())) {
      failures.add('$key stale cue');
    }
    for (final e in before.entries) {
      if (e.key != id && e.value != members[e.key]?.innerLife.encoded) {
        failures.add('$key changed ${e.key}');
      }
    }
  }
  return calls;
}

// Exercise real stored variants and speaker ownership after a conversation.
// Reopening, selecting, editing and deleting must never schedule a judge.
Future<List<List<String>>> checkHistory(
  ChatService chat,
  List<String> attempts,
  void Function() start,
  String? Function() cue,
  List<String> failures,
) async {
  final calls = <List<String>>[];
  final tip = chat.messages.length - 1;
  final original = chat.messages.last;
  final owner = original.characterId;
  final index = original.swipeIndex;
  final body = original.displayText;
  final group = chat.isGroupMode;
  final previous = InnerLife.read(original.activeMetadata?[innerBeforeKey]);
  Map<String, String?> snapshot() => group
      ? {
          for (final e in chat.realism.groups.members.entries)
            e.key: e.value.innerLife.encoded,
        }
      : {'': chat.realism.mood.inner.encoded};
  final after = snapshot();
  final prior = {
    ...after,
    if (original.activeMetadata?[innerBeforeKey] != null)
      (group ? owner! : ''): previous.encoded,
  };
  void compare(String event, Map<String, String?> want) {
    if (!mapEquals(snapshot(), want)) {
      failures.add('Wrong speaker state after $event');
    }
  }

  Future<void> step(
    String name,
    Future<void> Function() action, {
    bool local = false,
  }) async {
    final offset = attempts.length;
    start();
    await action();
    while (chat.isTurnBusy) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final batch = attempts.skip(offset).toList()..sort();
    calls.add(batch);
    print('HISTORY $name $batch');
    if (local && batch.isNotEmpty) {
      failures.add('Unexpected requests for $name');
    }
    if (!local && !batch.contains('text/reply')) {
      failures.add('No reply for $name');
    }
    if (batch.any((a) => a.split('/').length > 2)) {
      failures.add('$name HTTP error');
    }
  }

  Future<void> reopen() async {
    await chat.flushPendingSaves();
    expect(chat.currentSessionId, isNotNull);
    await chat.reloadCurrentSession();
  }

  await step('reopen', reopen, local: true);
  compare('reopen', after);
  if (group) {
    chat.setNextCharacter(
      chat.groupCharacters.firstWhere((c) => chat.characterIdFor(c) != owner),
    );
  }
  await step('regenerate', () => chat.regenerateLastMessage());
  expect(chat.messages.last.characterId, owner);
  expect(chat.messages.last.swipeIndex, isNot(index));
  await step('swipe', () => chat.selectSwipe(tip, index), local: true);
  compare('swipe', after);
  await step('reopen variant', reopen, local: true);
  expect(chat.messages.last.displayText, body);
  compare('reopening selected variant', after);
  await step('continue', chat.continueGeneration);
  compare('continue', after);
  expect(cue(), isNull);
  expect(chat.messages.last.displayText, startsWith(body.trimRight()));
  await step('delete reply', () => chat.deleteMessage(tip), local: true);
  compare('delete reply', prior);
  expect(chat.messages.last.isUser, isTrue);
  await step('edit user', () async {
    chat.editMessage(tip - 1, 'Let us think it over.');
    await chat.flushPendingSaves();
  }, local: true);
  compare('edit user', prior);
  await step('delete user', () => chat.deleteMessage(tip - 1), local: true);
  compare('delete user', prior);
  return calls;
}
