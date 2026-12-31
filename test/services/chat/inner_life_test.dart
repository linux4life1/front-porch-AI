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
import 'package:front_porch_ai/services/chat/mood_physics.dart';
import 'package:front_porch_ai/services/services.dart';

import '../../../integration_test/support/e2e_sandbox.dart';
import '../../helpers/chat_db_teardown.dart';

const lead = MoodState(label: 'pride', intensity: 'strong', cause: 'a new job');
InnerLife start() => const InnerLife.empty().advance(
  MoodState.neutral,
  lead,
  'Hiding fear of distance',
);
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'independent slots decay only on complete readings, never by restoring',
    () {
      final first = start();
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
      budgetMap: {'state': 20},
      sectionMap: {'state': 'Mood\n$cue\nNeeds'},
    );
    expect(store.sections['state'], isNot(contains('fear')));
    expect(store.lastSend!.toJsonString(), isNot(contains('fear')));
    expect(store.sections['state'], contains('Needs'));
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
      expect(mood.visibleFeelings(null), isNull);
      await settings.setShowInnerFeelings(true);
      expect(mood.visibleFeelings(null)!.single, contains('distance'));
      await settings.setInnerLifeEnabled(false);
      expect(mood.visibleFeelings(null), isNull);
      await chat.swipeMessage(3, 1);
      expect(mood.inner.feelings, isEmpty);
      await chat.swipeMessage(3, -1);
      expect(mood.inner.json, state);
      await settings.setInnerLifeEnabled(true);
      expect(
        InnerLife.read((await db.getSessionById('inner'))!.innerLife).json,
        state,
      );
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
      expect(group.members[first]!.innerLife.json, state);
      expect(group.members[second]!.innerLife.json, other.json);
      expect(mood.visibleFeelings(first)!.single, contains('distance'));
      expect(mood.visibleFeelings(second)!.single, contains('departure'));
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
    },
  );
}
