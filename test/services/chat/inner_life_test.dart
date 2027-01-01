// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:front_porch_ai/utils/group_realism_blobs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/inner_life.dart';
import 'package:front_porch_ai/services/chat/inner_life_days.dart';
import 'package:front_porch_ai/services/chat/long_skip_settle.dart';
import 'package:front_porch_ai/services/chat/mood_physics.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/facade/chat_realism_read.dart';

import '../../../integration_test/support/e2e_sandbox.dart';
import '../../helpers/chat_db_teardown.dart';
import '../../helpers/reprocess_needs_harness.dart'
    show
        RecordingLlm,
        ReprocessHarness,
        needsCard,
        setupReprocessPathProviderMock;

class _Requests extends RecordingLlm {
  int requests = 0;
  int cues = 0;
  final moodPrompts = <String>[];

  @override
  Stream<String> generateStream(GenerationParams params) {
    requests++;
    if (params.prompt.contains('emotion_intensity')) {
      moodPrompts.add(params.prompt);
    }
    if ('${params.systemPrompt}\n${params.prompt}'.contains(
      'Underneath, there is also ',
    )) {
      cues++;
    }
    return super.generateStream(params);
  }
}

const lead = MoodState(label: 'pride', intensity: 'strong', cause: 'a new job');
InnerLife start() => const InnerLife.empty().advance(
  MoodState.neutral,
  lead,
  'Hiding fear of distance',
);

enum _Replay { missingMoodRegen, replySkipRescore, manualClockRescore }

class _ClockProbe extends RecordingLlm {
  final bool noEmotion;
  _ClockProbe(this.noEmotion);
  @override
  Stream<String> generateStream(GenerationParams params) {
    final p = params.prompt;
    if (noEmotion &&
        p.contains('emotion_intensity') &&
        !p.contains('relationship_delta')) {
      return Stream.value('{}');
    }
    if (!noEmotion && p.contains('minutes_elapsed')) {
      return Stream.value(
        '{"minutes_elapsed":30,"new_day":false,"days_elapsed":3}',
      );
    }
    return super.generateStream(params);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final group in [false, true]) {
    for (final path in _Replay.values) {
      test(
        '$path preserves story days in ${group ? "group" : "solo"}',
        () async {
          setupReprocessPathProviderMock();
          final h = ReprocessHarness();
          await h.boot();
          addTearDown(h.dispose);
          await h.storage.realismSettings.setPassageOfTimeDefault(true);
          await h.storage.realismSettings.setInnerLifeEnabled(true);
          final chat = h.chat;
          final mood = chat.realism.mood;
          final members = chat.realism.groups;
          final grief = const InnerLife.empty().advance(
            MoodState.neutral,
            lead,
            'Hidden grief over the funeral',
          );
          final ids = <String>[];
          if (group) {
            final (a, b) = await h.groupWithTwoReplies();
            for (final index in [a, b]) {
              final id = chat.messages[index].characterId!;
              ids.add(id);
              members.memberForWrite(id).innerLife = grief;
            }
          } else {
            await h.oneToOneWithStampedReply(needsCard('Casey'));
            mood.inner = grief;
            ids.add('');
          }
          mood.patchLatestReplyStamps();
          final regen = path == _Replay.missingMoodRegen;
          final manual = path == _Replay.manualClockRescore;
          if (!manual) {
            final probe = _ClockProbe(regen);
            if (!regen) probe.mouth = '*Three days later, she visits again.*';
            chat.testLlmServiceOverride = probe;
          }
          await chat.sendMessage(
            regen ? '*A few days later, I visit again.*' : '*I visit again.*',
          );
          await h.settleTurn();
          final index = chat.messages.length - 1;
          if (manual) {
            for (final days in [1, 2]) {
              await chat.setStoryClock(
                chat.timeService.clock.add(Duration(days: days)),
              );
            }
          }
          final clock = chat.timeService.clock;
          InnerLife read(String id) =>
              group ? members.members[id]!.innerLife : mood.inner;
          final saved = {for (final id in ids) id: read(id).encoded};
          for (final id in ids) {
            expect(read(id).feelings.single.days, 3);
          }
          if (regen) {
            expect(
              chat.messages[index].activeMetadata?[innerBeforeKey],
              isNull,
            );
            await chat.regenerateLastMessage();
            await h.settleTurn();
          } else {
            for (var i = 0; i < 2; i++) {
              expect(
                await chat.reprocessFeelings(index),
                FeelingsRescore.scored,
              );
            }
          }
          expect(chat.timeService.clock, clock);
          void check() {
            for (final id in ids) {
              expect(read(id).encoded, saved[id], reason: id);
            }
          }

          check();
          await chat.loadSession(chat.currentSessionId!);
          check();
        },
      );
    }
  }
  test(
    'rescoring a returning group member keeps missed dialogue private',
    () async {
      setupReprocessPathProviderMock();
      final h = ReprocessHarness();
      await h.boot();
      addTearDown(h.dispose);
      await h.storage.realismSettings.setInnerLifeEnabled(true);
      await h.storage.memorySettings.setGroupPresenceContextEnabled(true);
      final chat = h.chat;
      final (a, b) = await h.groupWithTwoReplies();
      final recorder = _Requests();
      chat.testLlmServiceOverride = recorder;
      final absent = chat.messages[b].characterId!;
      CharacterCard speakerAt(int index) => chat.groupCharacters.firstWhere(
        (c) => chat.characterIdFor(c) == chat.messages[index].characterId,
      );
      expect(await chat.setGroupMemberAway(absent, away: true), isTrue);
      chat.setNextCharacter(speakerAt(a));
      await chat.sendMessage('The private observatory key.');
      await h.settleTurn();
      expect(await chat.setGroupMemberAway(absent, away: false), isTrue);
      recorder.moodPrompts.clear();
      chat.setNextCharacter(speakerAt(b));
      await chat.sendMessage('Welcome back.');
      await h.settleTurn();
      expect(chat.messages.last.characterId, absent);
      expect(recorder.moodPrompts.single, isNot(contains('observatory')));
      recorder.moodPrompts.clear();
      expect(
        await chat.reprocessFeelings(chat.messages.length - 1),
        FeelingsRescore.scored,
      );
      expect(recorder.moodPrompts.single, contains('Welcome back.'));
      expect(recorder.moodPrompts.single, isNot(contains('observatory')));
      expect(chat.realism.turnTranscript, isNull);
    },
  );

  test('full solo export and import preserve a paused feeling', () async {
    setupReprocessPathProviderMock();
    final h = ReprocessHarness();
    await h.boot();
    addTearDown(h.dispose);
    final chat = h.chat;
    await h.storage.realismSettings.setInnerLifeEnabled(true);
    await h.oneToOneWithStampedReply(needsCard('Casey'));
    final mood = chat.realism.mood;
    mood.inner = start();
    mood.patchTipStamp();
    expect(await mood.setInnerLifeSwitch(null, false), isTrue);
    final bytes = await chat.exportToFpchat();
    expect(await mood.setInnerLifeSwitch(null, true), isTrue);
    final result = await chat.importChatPackage(bytes!);
    expect(result.fullRestore, isTrue);
    expect(mood.inner.json, start().json);
    expect(mood.switchFor(null), isFalse);
    await chat.loadSession(chat.currentSessionId!);
    expect(mood.switchFor(null), isFalse);
  });

  test(
    'buried group swipe restores its author even if only others spoke later',
    () async {
      setupReprocessPathProviderMock();
      final h = ReprocessHarness();
      await h.boot();
      addTearDown(h.dispose);
      await h.storage.realismSettings.setInnerLifeEnabled(true);
      final (a, b) = await h.groupWithTwoReplies();
      final chat = h.chat;
      final original = chat.messages[a];
      final id = original.characterId!;
      expect(chat.messages[b].characterId, isNot(id));
      final alternate = <String, dynamic>{
        'realism_state': {...lead.toStamp(), innerLifeKey: start().json},
      };
      chat.realism.session.messages[a] = ChatMessage(
        text: original.text,
        sender: original.sender,
        isUser: false,
        characterId: id,
        swipes: [original.text, 'A different reply.'],
        swipeMetadata: [original.activeMetadata, alternate],
      );
      InnerLife read() => chat.realism.groups.members[id]!.innerLife;
      expect(read().feelings, isEmpty);
      await chat.swipeMessage(a, 1);
      expect(read().json, start().json);
      await chat.loadSession(chat.currentSessionId!);
      expect(read().json, start().json);
      await chat.swipeMessage(a, -1);
      expect(read().feelings, isEmpty);
    },
  );

  test('forking a solo preserves the disabled switch', () async {
    setupReprocessPathProviderMock();
    final h = ReprocessHarness();
    await h.boot();
    addTearDown(h.dispose);
    await h.storage.realismSettings.setInnerLifeEnabled(true);
    final idx = await h.oneToOneWithStampedReply(needsCard('Test'));
    final mood = h.chat.realism.mood;
    mood.inner = start();
    mood.patchTipStamp();
    expect(await mood.setInnerLifeSwitch(null, false), isTrue);
    final parent = h.chat.currentSessionId;
    await h.chat.forkFromMessage(idx);
    expect(h.chat.currentSessionId, isNot(parent));
    expect(mood.inner.feelings.single.label, 'fear');
    expect(mood.enabled, isFalse);
    await h.chat.loadSession(h.chat.currentSessionId!);
    expect(mood.enabled, isFalse);
  });

  test('a shared skip ages both speakers once while only the respondent recalls it', () async {
    setupReprocessPathProviderMock();
    final h = ReprocessHarness();
    await h.boot();
    addTearDown(h.dispose);
    final requests = _Requests();
    h.chat.testLlmServiceOverride = requests;
    await h.storage.realismSettings.setPassageOfTimeDefault(true);
    await h.storage.realismSettings.setInnerLifeEnabled(true);
    final (a, b) = await h.groupWithTwoReplies();
    final ids = [
      for (final index in [a, b]) h.chat.messages[index].characterId!,
    ];
    final group = h.chat.realism.groups;
    for (final id in ids) {
      group.memberForWrite(id).innerLife = start();
    }
    h.chat.realism.mood.patchLatestReplyStamps();
    await h.chat.sendMessage('*A few days later, we talk about the distance.*');
    await h.settleTurn();
    final reply = h.chat.messages.last;
    final speaker = reply.characterId;
    expect(ids, contains(speaker));
    final after = <String, String?>{};
    for (final id in ids) {
      final life = group.members[id]!.innerLife;
      expect(life.feelings.single.level, 1);
      expect(life.feelings.single.days, 3);
      expect(life.feelings.single.turns, id == speaker ? 1 : 0);
      after[id] = life.encoded;
    }
    expect(requests.cues, 1);
    await h.chat.regenerateLastMessage();
    await h.settleTurn();
    for (final id in ids) {
      expect(group.members[id]!.innerLife.encoded, after[id]);
    }
    expect(requests.cues, 2);
  });

  test('a long skip and its regeneration recall a concern with unchanged request counts', () async {
    setupReprocessPathProviderMock();
    Future<List<int>> run(bool enabled) async {
      final h = ReprocessHarness();
      await h.boot();
      try {
        final requests = _Requests();
        h.chat.testLlmServiceOverride = requests;
        await h.storage.realismSettings.setPassageOfTimeDefault(true);
        await h.storage.realismSettings.setInnerLifeEnabled(enabled);
        await h.oneToOneWithStampedReply(needsCard('Casey'));
        final mood = h.chat.realism.mood;
        mood.inner = InnerLife.read(start().encoded);
        mood.patchTipStamp();
        final initial = requests.requests;
        await h.chat.sendMessage(
          '*Two weeks later, I mention the distance again.*',
        );
        await h.settleTurn();
        final sent = requests.requests;
        final landed = mood.inner.encoded;
        expect(sent, greaterThan(initial));
        expect(mood.inner.feelings.single.level, enabled ? 1 : 2);
        expect(requests.cues, enabled ? 1 : 0);
        final reply = h.chat.messages.length - 1;
        final snap = h.chat.replyContextSnapshot(reply)!;
        expect(snap.innerLifeCueSent, enabled);
        expect(
          snap.toJsonString(),
          isNot(contains('Underneath, there is also')),
        );
        await h.chat.regenerateLastMessage();
        await h.settleTurn();
        expect(mood.inner.encoded, landed);
        expect(requests.cues, enabled ? 2 : 0);
        final regen = requests.requests;
        await h.chat.continueGeneration();
        await h.settleTurn();
        expect(mood.inner.encoded, landed);
        expect(requests.cues, enabled ? 2 : 0);
        await h.chat.swipeMessage(reply, -1);
        expect(mood.inner.encoded, landed);
        await h.chat.loadSession(h.chat.currentSessionId!);
        expect(mood.inner.encoded, landed);
        return [sent - initial, regen - sent, requests.requests - regen];
      } finally {
        await h.dispose();
      }
    }

    final off = await run(false);
    final on = await run(true);
    expect(on, off);
  });
  test(
    'independent slots decay only on complete readings, never by restoring',
    () {
      // Use an ordinary fear here. Separation now needs a resolution.
      final first = const InnerLife.empty().advance(
        MoodState.neutral,
        lead,
        'Hiding fear of thunder',
      );
      expect(first.feelings.single.label, 'fear');
      expect(first.cue?.open, false);
      final a = InnerLife.read(first.encoded);
      expect(a.cue, isNull);
      expect(a.json, first.json);
      expect(a.accept(lead, lead, '{"emotion":"pride"'), same(a));
      final two = a.advance(lead, lead, 'Joy mixed with gratitude for support');
      expect(two.feelings.length, 2);
      expect(two.feelings.first.quiet, 1);
      expect(
        two.advance(lead, lead, 'Hidden grief over departure').feelings.length,
        2,
      );
      expect(two.withoutLead('fear').feelings.length, 1);
      expect(two.days(2).feelings, isEmpty);
      expect(two.days(-1), same(two));
      var f = a;
      for (var i = 1; i <= 8; i++) {
        f = f.advance(lead, lead, '');
        expect(f.cue != null, i == 2);
        if (i == 4) expect(f.feelings.single.level, 1);
      }
      expect(f.feelings, isEmpty);
    },
  );

  test(
    'resolution is topic specific, negation is quiet, imports are bounded',
    () {
      final first = start();
      expect(
        first.advance(lead, lead, 'Fear of flying vanished').feelings,
        isNotEmpty,
      );
      expect(
        first.advance(lead, lead, 'Fear of distance vanished').feelings,
        isEmpty,
      );
      expect(
        first
            .advance(lead, lead, 'Growing fear of distance')
            .feelings
            .single
            .level,
        3,
      );
      expect(
        first
            .advance(lead, lead, 'Easing fear of distance')
            .feelings
            .single
            .level,
        1,
      );
      final open = first.advance(lead, lead, 'Admitted fear of distance');
      expect(open.replyCue(group: true), contains('unspoken'));
      expect(open.replyCue(group: false), contains('natural'));
      expect(
        open
            .advance(lead, lead, 'Hiding fear of distance')
            .feelings
            .single
            .open,
        false,
      );
      expect(
        const InnerLife.empty()
            .advance(lead, lead, 'Never hiding fear')
            .feelings,
        isEmpty,
      );
      for (final v in [
        null,
        'bad',
        {'v': 2},
        {
          'v': 1,
          'A': {...first.feelings.single.json, 'why': '{{char}}'},
        },
        {
          'v': 1,
          'A': {...first.feelings.single.json, 'level': 99},
        },
      ]) {
        expect(InnerLife.read(v).feelings, isEmpty);
      }
    },
  );

  test('carry only unresolved reversals and respect explicit denials', () {
    const empty = InnerLife.empty();
    const loss = MoodState(label: 'sadness', intensity: 'strong');
    final carry = empty.advance(lead, loss, 'The distance hit me');
    expect(carry.feelings.single.label, 'pride');
    expect(carry.feelings.single.level, 2);
    expect(carry.cue?.open, false);
    expect(empty.advance(lead, loss, 'Pride was gone').feelings, isEmpty);
    expect(
      empty.advance(lead, loss, 'I no longer feel proud').feelings,
      isEmpty,
    );
    expect(
      empty.advance(lead, loss, 'No more pride, only sadness').feelings,
      isEmpty,
    );
    for (final reason in [
      'No hidden fear of distance',
      'I am not hiding fear of distance',
      'I feel no pride, only sadness',
      'I am no longer hiding fear of distance',
    ]) {
      expect(
        empty.advance(MoodState.neutral, lead, reason).feelings,
        isEmpty,
        reason: reason,
      );
    }
    final hidden = empty.advance(
      MoodState.neutral,
      loss,
      'Pride masks the terror of losing our home',
    );
    expect(hidden.cue?.label, 'fear');
  });

  test('context inspector cannot retain a private cue', () {
    final store = ContextBudgetStore();
    final cue = start().replyCue(group: false);
    expect(cue, isNot(contains('distance')));
    store.recordLastSend(
      innerLifeCueSent: true,
      budgetMap: {'state': 20},
      sectionMap: {'state': 'Mood\n$cue\nNeeds'},
    );
    expect(store.sections['state'], isNot(contains('fear')));
    expect(store.lastSend!.toJsonString(), isNot(contains('fear')));
    expect(store.sections['state'], contains('Needs'));
    expect(store.lastSend!.toJson()['innerLifeCueSent'], isTrue);
    final saved = store.persistJson();
    store.clear();
    store.loadFromJson(saved);
    expect(store.lastSend!.innerLifeNote, contains('Cue sent'));
    expect(
      ContextViewerSnapshot.tryParse({
        'budget': {'state': 1},
      })!.innerLifeNote,
      contains('unavailable'),
    );
    // A user quoting the instruction in history cannot create a receipt.
    store.recordLastSend(
      budgetMap: {'history': 1},
      sectionMap: {'history': cue},
    );
    expect(store.lastSend!.toJson()['innerLifeCueSent'], isFalse);
  });

  test(
    'schema 80 with a populated session upgrades without seeding a feeling',
    () async {
      final dir = await Directory.systemTemp.createTemp('inner_upgrade_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File.fromUri(dir.uri.resolve('session.sqlite'));
      final before = AppDatabase.forTesting(executor: NativeDatabase(file));
      await before.insertSession(
        SessionsCompanion.insert(
          id: 'old',
          emotionCause: const Value('the garden'),
        ),
      );
      await before.customStatement(
        'ALTER TABLE sessions DROP COLUMN inner_life',
      );
      await before.customStatement('PRAGMA user_version=80');
      await before.close();
      final after = AppDatabase.forTesting(executor: NativeDatabase(file));
      addTearDown(after.close);
      final session = await after.getSessionById('old');
      expect(session?.emotionCause, 'the garden');
      expect(session?.innerLife, isNull);
    },
  );

  test(
    'real session, swipe, reveal, disabled restore, buried rewrite and reload',
    () async {
      final root = await Directory.systemTemp.createTemp('inner_test');
      final old = PathProviderPlatform.instance;
      PathProviderPlatform.instance = SandboxPathProvider(root.path);
      addTearDown(() async {
        PathProviderPlatform.instance = old;
        await root.delete(recursive: true);
      });
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();
      await storage.initialized;
      final db = AppDatabase.forTesting();
      final chat = ChatService(
        KoboldService(storage),
        UserPersonaService(db),
        storage,
        WorldRepository(storage, db),
      )..setDatabase(db);
      addTearDown(() => disposeChatThenCloseDb(chat, db));
      final settings = storage.realismSettings;
      await settings.setInnerLifeEnabled(true);
      final state = start().json;
      await db.insertSession(
        SessionsCompanion.insert(
          id: 'inner',
          characterId: const Value('partner'),
          realismEnabled: const Value(true),
          innerLife: Value(jsonEncode(state)),
        ),
      );
      for (var i = 0; i < 4; i++) {
        final user = i.isEven;
        final meta = [
          {
            'realism_state': {...lead.toStamp(), innerLifeKey: state},
          },
          {
            'realism_state': {...lead.toStamp()},
          },
        ];
        await db.insertMessage(
          MessagesCompanion.insert(
            id: 'm$i',
            sessionId: 'inner',
            position: i,
            sender: user ? 'You' : 'Partner',
            isUser: user,
            swipes: Value(jsonEncode(user ? ['hi'] : ['one', 'two'])),
            metadata: Value(user ? null : jsonEncode(meta.first)),
            swipeMetadata: Value(user ? null : jsonEncode(meta)),
          ),
        );
      }
      await chat.setActiveCharacter(
        CharacterCard(name: 'Partner')..dbId = 'partner',
      );
      await chat.loadSession('inner');
      final mood = chat.realism.mood;
      expect(mood.inner.json, state);
      final web = ChatRealismRead(chat);
      expect(mood.visibleFeelings(null), isNull);
      expect(web.snapshot()['innerLifeSwitch'], isTrue);
      expect(web.snapshot()['emotionLevel'], mood.state.intensityRank);
      expect(web.snapshot(), isNot(contains('innerLifeDetails')));
      await settings.setShowInnerFeelings(true);
      final feeling = mood.visibleFeelings(null)!.single;
      expect(feeling.why, contains('distance'));
      final shown = web.snapshot();
      expect(shown['innerLife'], [feeling.line]);
      expect((shown['innerLifeDetails'] as List).single, {
        'name': 'Fear',
        'strength': 'Moderate',
        'level': 2,
        'open': false,
        'explanation': 'Hiding fear of distance',
      });
      mood.inner = start();
      final injection = chat.realism.realismStateInjection;
      final block = injection.buildRealismStateInjection();
      expect(
        injection.withInnerLife(block),
        contains('Underneath, there is also fear.'),
      );
      expect(await mood.setInnerLifeSwitch(null, false), isTrue);
      expect(injection.withInnerLife(block), block);
      await chat.swipeMessage(3, 1);
      await chat.swipeMessage(3, -1);
      expect(mood.enabled, isFalse);
      expect(settings.innerLifeEnabled, isTrue);
      expect(mood.enabled, isFalse);
      expect(web.snapshot()['innerLifeSwitch'], isFalse);
      expect(web.snapshot(), isNot(contains('innerLife')));
      mood.easeForDays(3);
      expect(mood.inner.json, state);
      await chat.loadSession('inner');
      expect(mood.enabled, isFalse);
      expect(await mood.setInnerLifeSwitch(null, true), isTrue);
      expect(mood.visibleFeelings(null)!.single.name, 'Fear');
      await settings.setInnerLifeEnabled(false);
      expect(web.snapshot(), isNot(contains('innerLifeSwitch')));
      expect(mood.visibleFeelings(null), isNull);
      expect(web.snapshot(), isNot(contains('innerLifeDetails')));
      await chat.swipeMessage(3, 1);
      expect(mood.inner.feelings, isEmpty);
      await chat.swipeMessage(3, -1);
      expect(mood.inner.json, state);
      await settings.setInnerLifeEnabled(true);
      expect(
        InnerLife.read((await db.getSessionById('inner'))!.innerLife).json,
        state,
      );
      mood.easeForDays(7);
      LongSkipSettle(chat.realism.scope).settle();
      expect(mood.inner.feelings.single.level, 1);
      expect(mood.inner.cue, isNull);
      await chat.swipeMessage(1, 1);
      expect(mood.inner.feelings, isEmpty);
      await chat.loadSession('inner');
      expect(chat.realism.mood.inner.feelings, isEmpty);
      await chat.swipeMessage(3, 1);
      await chat.swipeMessage(3, -1);
      expect(mood.inner.feelings, isEmpty);

      // Group restore must address the reply author, even when another
      // character owns the current scalar registers.
      final ids = ['east', 'west'];
      final blobs = buildGroupRealismBlobs(
        seeds: {for (final id in ids) id: defaultGroupMemberRealismSeed()},
        needsEnabled: false,
        timeOfDay: 'evening',
        dayCount: 1,
        storyStartDate: '2026-01-01',
      );
      await db.insertGroup(
        GroupsCompanion.insert(
          id: 'group',
          name: 'Garden',
          defaultMemberRealismState: Value(blobs.defaultMemberJson),
          baselineRealismState: Value(blobs.baselineJson),
        ),
      );
      for (final id in ids) {
        await db.insertGroupMember(
          GroupMembersCompanion.insert(
            id: id,
            groupId: 'group',
            name: id,
            firstMessage: const Value('Hello'),
          ),
        );
      }
      chat.setCharacterRepository(CharacterRepository(db, storage));
      await chat.setActiveGroup(
        GroupChat(
          id: 'group',
          name: 'Garden',
          defaultMemberRealismState: blobs.defaultMemberJson,
          baselineRealismState: blobs.baselineJson,
        ),
        groupRepo: GroupChatRepository(storage, db),
      );
      await chat.setRealismEnabled(true);
      final first = chat.characterIdFor(chat.groupCharacters.first);
      final second = chat.characterIdFor(chat.groupCharacters.last);
      final group = chat.realism.groups;
      group.turnSpeakerId = second;
      final other = const InnerLife.empty().advance(
        MoodState.neutral,
        lead,
        'Hidden grief over departure',
      );
      group.memberForWrite(second).innerLife = other;
      final meta = [
        {'realism_state': lead.toStamp()},
        {
          'realism_state': {...lead.toStamp(), innerLifeKey: state},
        },
      ];
      chat.realism.session.messages.add(
        ChatMessage(
          text: 'hello',
          sender: chat.groupCharacters.first.name,
          characterId: first,
          isUser: false,
          swipes: ['hello', 'hi'],
          swipeMetadata: meta,
        ),
      );
      await chat.swipeMessage(chat.messages.length - 1, 1);
      expect(await mood.setInnerLifeSwitch('missing', false), isFalse);
      expect(await mood.setInnerLifeSwitch(first, false), isTrue);
      expect(mood.enabledFor(first), isFalse);
      expect(mood.enabledFor(second), isTrue);
      expect(mood.visibleFeelings(first), isNull);
      final row = (await db.getSessionById(chat.currentSessionId!))!;
      final saved = jsonDecode(row.groupRealismState)['perChar'];
      expect(saved[first]['inner_life_switch'], isFalse);
      expect(saved[second]['inner_life_switch'], isNot(false));
      group.turnSpeakerId = first;
      expect(mood.enabled, isFalse);
      group.turnSpeakerId = second;
      expect(mood.enabled, isTrue);
      mood.easeMembersForDays(1);
      expect(group.members[first]!.innerLife.json, state);
      expect(group.members[second]!.innerLife.feelings.single.level, 1);
      group.memberForWrite(second).innerLife = other;
      expect(await mood.setInnerLifeSwitch(first, true), isTrue);
      expect(group.members[first]!.innerLife.json, state);
      expect(group.members[second]!.innerLife.json, other.json);
      expect(mood.visibleFeelings(first)!.single.why, contains('distance'));
      expect(mood.visibleFeelings(second)!.single.why, contains('departure'));
      expect(
        (await db.getSessionById(chat.currentSessionId!))!.innerLife,
        isNull,
      );
      final day = InnerLifeDays(chat.realism.scope);
      mood.easeMembersForDays(1);
      day.record(chat.messages.last);
      expect(group.members[second]!.innerLife.feelings.single.level, 1);
      await chat.swipeMessage(chat.messages.length - 1, -1);
      expect(group.members[first]!.innerLife.feelings, isEmpty);
      expect(group.members[second]!.innerLife.json, other.json);
      await chat.swipeMessage(chat.messages.length - 1, 1);
      expect(group.members[second]!.innerLife.feelings.single.level, 1);
      expect(group.members[first]!.innerLife.feelings.single.level, 1);
      mood.easeMembersForDays(6);
      LongSkipSettle(chat.realism.scope).settle();
      expect(group.members[second]!.innerLife.days(6).feelings, isNotEmpty);
      expect(group.members[second]!.innerLife.days(7).feelings, isEmpty);
      expect(group.members[first]!.innerLife.days(90).feelings, isNotEmpty);
    },
  );
}
