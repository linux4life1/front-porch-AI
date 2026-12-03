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

import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/database/database.dart' as db;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/pages/edit_group_page.dart';
import 'package:front_porch_ai/utils/utils.dart' show parseGroupRealismSeeds;

import '../../golden/support/fakes.dart';
import '../../golden/support/fakes_storage.dart';

class _RecordingGroups extends FakeGroupChatRepository {
  GroupChat? saved;
  @override
  Future<void> save(GroupChat group) async {
    saved = group;
  }

  @override
  Future<List<GroupMember>> getMembersForGroup(String groupId) async => const [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('all four tabs render, take edits, and Save round-trips', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final group = GroupChat(
      id: 'g1',
      name: 'Porch Regulars',
      stableId: 'Porch_Regulars_123',
      systemPrompt: 'Keep it cozy.',
      firstMessage: 'Evening, all.',
      inheritCharacterLorebooks: true,
    );

    final groups = _RecordingGroups();
    final chat = FakeChatService();
    final storage = FakeStorageService();
    final worlds = FakeWorldRepository();
    final characters = FakeCharacterRepository([]);
    final database = db.AppDatabase.forTesting();
    for (final s in [groups, chat, storage, worlds, characters]) {
      addTearDown(s.dispose);
    }

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<GroupChatRepository>.value(value: groups),
          ChangeNotifierProvider<ChatService>.value(value: chat),
          ChangeNotifierProvider<StorageService>.value(value: storage),
          ChangeNotifierProvider<WorldRepository>.value(value: worlds),
          ChangeNotifierProvider<CharacterRepository>.value(value: characters),
          Provider<db.AppDatabase>.value(value: database),
        ],
        child: MaterialApp(home: EditGroupPage(group: group)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Porch Regulars'), findsWidgets, reason: 'Details tab must show the seeded group name');
    await tester.enterText(find.byType(EditableText).first, 'Porch Regulars (Renamed)');
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('Dialogue'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('First Message'), findsWidgets, reason: 'Dialogue tab landmark did not render');

    await tester.tap(find.text('Lorebook'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.ensureVisible(find.text('Add Entry'));
    expect(find.text('Add Entry'), findsWidgets, reason: 'Lorebook landmark did not render');

    final inherit = find.byKey(const Key('group-inherit-lore'));
    await tester.ensureVisible(inherit);
    await tester.tap(inherit);
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('Save'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(groups.saved, isNotNull, reason: 'Save must reach the repository');
    expect(groups.saved!.name, 'Porch Regulars (Renamed)');
    expect(
      groups.saved!.stableId,
      'Porch_Regulars_123',
      reason: 'the portable stable id must survive an edit round-trip',
    );
    expect(
      groups.saved!.inheritCharacterLorebooks,
      isFalse,
      reason:
          'the inherit toggle flip (lore part) must round-trip '
          'through Save — proves a cross-part edit reaches the model',
    );
  });

  group('a group forked before the fix', () {
    const town = 'town';

    Future<({_RecordingGroups groups, db.AppDatabase database})> pumpEdit(WidgetTester tester, GroupChat group) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final groups = _RecordingGroups();
      final chat = FakeChatService();
      final storage = FakeStorageService();
      final worlds = FakeWorldRepository([
        World(
          id: town,
          name: 'Bletchfield',
          lorebook: Lorebook(entries: []),
          biomeId: 'temperate',
        ),
      ]);
      final characters = FakeCharacterRepository([]);
      for (final s in [groups, chat, storage, worlds, characters]) {
        addTearDown(s.dispose);
      }
      final database = db.AppDatabase.forTesting(sameIsolate: true);
      addTearDown(database.close);
      await tester.runAsync(() async {
        await database.insertSession(db.SessionsCompanion.insert(id: 'one', characterId: const Value('char-host')));
        await database.insertSession(
          db.SessionsCompanion.insert(id: 'forked', groupId: Value(group.id), parentSession: const Value('one')),
        );
        await database.setChatWorldAttachments('forked', primaryId: town);
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<GroupChatRepository>.value(value: groups),
              ChangeNotifierProvider<ChatService>.value(value: chat),
              ChangeNotifierProvider<StorageService>.value(value: storage),
              ChangeNotifierProvider<WorldRepository>.value(value: worlds),
              ChangeNotifierProvider<CharacterRepository>.value(value: characters),
              Provider<db.AppDatabase>.value(value: database),
            ],
            child: MaterialApp(home: EditGroupPage(group: group)),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      return (groups: groups, database: database);
    }

    final blank = GroupChat(id: 'g-forked', name: 'Nia and Marisol');

    testWidgets('opening it shows the notice and changes nothing', (tester) async {
      final r = await pumpEdit(tester, blank);
      expect(
        find.byKey(const ValueKey('edit-group-fork-notice')),
        findsOneWidget,
        reason: 'a group with no world, forked from a chat that has one',
      );
      expect(find.textContaining('no world'), findsOneWidget);
      expect(r.groups.saved, isNull, reason: 'loading must not write');
    });

    testWidgets('"Use the chat\'s settings" fills the editor; Save writes it', (tester) async {
      final r = await pumpEdit(tester, blank);
      await tester.tap(find.byKey(const ValueKey('edit-group-fork-use')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Filled in from that chat. Press Save to keep it.'), findsOneWidget);
      expect(r.groups.saved, isNull, reason: 'filling the editor in is not a save');

      await tester.tap(find.text('Save'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(r.groups.saved, isNotNull);
      expect(r.groups.saved!.worldIds, [town], reason: 'new chats now start in the world the chat is in');
      expect(
        r.groups.saved!.inheritCharacterLorebooks,
        isFalse,
        reason:
            'Inherit reaches open chats, so only its own switch '
            'turns it on',
      );
      final forked = await tester.runAsync(() => r.database.getSessionById('forked'));
      final slots = await tester.runAsync(() => r.database.getChatWorldAttachments('forked'));
      expect(forked!.groupId, blank.id);
      expect(slots!.primaryId, town, reason: 'the open chat keeps its own place');
    });

    testWidgets('once filled in, keeping Inherit off does not bring it back', (tester) async {
      await pumpEdit(tester, GroupChat(id: 'g-forked', name: 'Nia and Marisol', worldIds: const [town]));
      expect(
        find.byKey(const ValueKey('edit-group-fork-notice')),
        findsNothing,
        reason: 'Inherit off is a choice, not a missing setting',
      );
    });
  });

  group('the forked-group notice names its chat and can be left', () {
    Future<_RecordingGroups> pumpForked(WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final groups = _RecordingGroups();
      final chat = FakeChatService();
      final storage = FakeStorageService();
      final worlds = FakeWorldRepository([
        World(
          id: 'creek',
          name: 'Hollow Creek',
          lorebook: Lorebook(entries: []),
          biomeId: 'temperate',
        ),
      ]);
      final characters = FakeCharacterRepository([]);
      for (final s in [groups, chat, storage, worlds, characters]) {
        addTearDown(s.dispose);
      }
      final database = db.AppDatabase.forTesting(sameIsolate: true);
      addTearDown(database.close);
      await tester.runAsync(() async {
        await database.into(database.characters).insert(db.CharactersCompanion.insert(id: 'c-j', name: 'Juniper'));
        await database.insertSession(db.SessionsCompanion.insert(id: 'one', characterId: const Value('c-j')));
        await database.insertSession(
          db.SessionsCompanion.insert(
            id: 'forked',
            groupId: const Value('g-wren'),
            parentSession: const Value('one'),
            realismEnabled: const Value(true),
            needsSimEnabled: const Value(true),
          ),
        );
        await database.setChatWorldAttachments('forked', primaryId: 'creek');
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<GroupChatRepository>.value(value: groups),
              ChangeNotifierProvider<ChatService>.value(value: chat),
              ChangeNotifierProvider<StorageService>.value(value: storage),
              ChangeNotifierProvider<WorldRepository>.value(value: worlds),
              ChangeNotifierProvider<CharacterRepository>.value(value: characters),
              Provider<db.AppDatabase>.value(value: database),
            ],
            child: MaterialApp(
              home: EditGroupPage(
                group: GroupChat(id: 'g-wren', name: 'Juniper & Wren'),
              ),
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      return groups;
    }

    testWidgets('it names Juniper and lists what it would fill in', (tester) async {
      await pumpForked(tester);
      expect(find.text('This group started from your chat with Juniper.'), findsOneWidget);
      expect(find.text('Realism on · Needs on'), findsOneWidget);
      expect(find.text('Hollow Creek'), findsWidgets);
      expect(find.text("Read Juniper's lorebook"), findsOneWidget);
    });

    testWidgets('"Leave as is" hides it and saves nothing', (tester) async {
      final groups = await pumpForked(tester);
      await tester.tap(find.byKey(const ValueKey('edit-group-fork-leave')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const ValueKey('edit-group-fork-notice')), findsNothing);
      expect(groups.saved, isNull);
    });
  });

  testWidgets('"Use the chat\'s settings" starts each member from their card', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final root = Directory.systemTemp.createTempSync('fpai_edit_cards_');
    final storage = _GroupsAt(root);
    final groups = _MemberGroups([
      GroupMember(
        id: 'mem-nia',
        groupId: 'g-carded',
        name: 'Nia',
        avatarFilename: 'mem-nia.png',
        frontPorchExtensions: FrontPorchExtensions(
          shortTermBond: 90,
          longTermBond: 150,
          trustLevel: -30,
          characterEmotion: 'wary',
          needsBaselineHunger: 35,
        ).toJson(),
      ),
    ]);
    final chat = FakeChatService();
    final worlds = FakeWorldRepository();
    final characters = FakeCharacterRepository([]);
    for (final s in [groups, chat, storage, worlds, characters]) {
      addTearDown(s.dispose);
    }
    final database = db.AppDatabase.forTesting(sameIsolate: true);
    addTearDown(database.close);
    await tester.runAsync(() async {
      final avatars = Directory('${root.path}/groups/g-carded/avatars')..createSync(recursive: true);
      File('${avatars.path}/mem-nia.png').writeAsBytesSync(const [0]);
      await database.insertSession(db.SessionsCompanion.insert(id: 'one', characterId: const Value('char-nia')));
      await database.insertSession(
        db.SessionsCompanion.insert(
          id: 'forked',
          groupId: const Value('g-carded'),
          parentSession: const Value('one'),
          realismEnabled: const Value(true),
          needsSimEnabled: const Value(true),
        ),
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<GroupChatRepository>.value(value: groups),
            ChangeNotifierProvider<ChatService>.value(value: chat),
            ChangeNotifierProvider<StorageService>.value(value: storage),
            ChangeNotifierProvider<WorldRepository>.value(value: worlds),
            ChangeNotifierProvider<CharacterRepository>.value(value: characters),
            Provider<db.AppDatabase>.value(value: database),
          ],
          child: MaterialApp(
            home: EditGroupPage(
              group: GroupChat(id: 'g-carded', name: 'Nia and Marisol'),
            ),
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byKey(const ValueKey('edit-group-fork-use')));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Save'));
    await tester.pump(const Duration(milliseconds: 400));

    final nia = parseGroupRealismSeeds(groups.saved!.defaultMemberRealismState)['mem-nia']!;
    expect(
      [nia['affection'], nia['longTermScore'], nia['trust'], nia['emotion']],
      [90, 150, -30, 'wary'],
      reason: 'THE BUG: the member came on at the neutral 35 / 40',
    );
    expect(nia['needs'], containsPair('hunger', 35));
  });
}

class _GroupsAt extends FakeStorageService {
  _GroupsAt(this.root);

  final Directory root;

  @override
  Directory get groupsDir => Directory('${root.path}/groups');
}

class _MemberGroups extends _RecordingGroups {
  _MemberGroups(this.members);

  final List<GroupMember> members;

  @override
  Future<List<GroupMember>> getMembersForGroup(String groupId) async => members;
}
