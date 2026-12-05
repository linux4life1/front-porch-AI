// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/group_card_importer.dart';
import 'package:front_porch_ai/services/group_member_card_save.dart';

import '../../helpers/reprocess_needs_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupReprocessPathProviderMock();

  test(
    'portable Scenario group and full chat restore retain the private snapshot',
    () async {
      final h = ReprocessHarness();
      addTearDown(h.dispose);
      await h.boot();
      await h.groupWithTwoReplies();
      final groups = GroupChatRepository(h.storage, h.db);
      h.chat.setGroupChatRepository(groups);
      final card = CharacterCard(name: 'Night Depot')
        ..setScenarioCard(true, 'Keep the platform quiet.');
      await h.repo.addCharacter(card);
      await h.chat.joinFull(card);
      final member = h.chat.groupCharacters.singleWhere(
        (c) => c.name == card.name,
      );
      expect(member.dbId, isNot(card.dbId));
      final memberId = member.dbId!;
      h.chat.queueSpeaker(member);
      await h.chat.sendMessage('I wait by the platform.');
      await h.settleTurn();
      expect(h.chat.messages.last.isScenarioProse, isTrue);
      final bytes = (await h.chat.exportToFpchat())!;

      member.setScenarioCard(true, 'Announce the evening train.');
      await saveGroupMemberCard(h.db, member);
      final privateRow = (await groups.getMembersForGroup(
        h.chat.activeGroup!.id,
      )).singleWhere((row) => row.id == memberId);
      expect(
        privateRow.toCharacterCard(resolvedImagePath: '').facilitationRules,
        'Announce the evening train.',
      );
      expect(
        (await h.repo.getCharacterCardById(card.dbId!))?.facilitationRules,
        'Keep the platform quiet.',
      );

      final portable = GroupCard.fromJson(
        GroupCard(
          name: 'Portable Last Train',
          members: h.chat.groupCharacters,
          turnOrder: 'roundRobin',
        ).toJson(),
      );
      final imported = await GroupCardImporter(
        groups,
        h.storage,
        h.db,
      ).importCard(portable);
      expect(imported.created, isTrue);
      expect(imported.failCount, 0);
      final importedGroup = groups.groups.singleWhere(
        (group) => group.name == imported.groupName,
      );
      final importedRow = (await groups.getMembersForGroup(
        importedGroup.id,
      )).singleWhere((row) => row.name == member.name);
      expect(importedRow.id, isNot(memberId));
      expect(
        importedRow.toCharacterCard(resolvedImagePath: '').facilitationRules,
        'Announce the evening train.',
      );

      await h.chat.startNewChat();
      expect(
        h.chat.sessionGenSettings.groupScenarios[memberId]?.rules,
        'Announce the evening train.',
      );
      expect((await h.chat.importChatPackage(bytes)).fullRestore, isTrue);
      expect(h.chat.messages.last.isScenarioProse, isTrue);
      expect(
        h.chat.sessionGenSettings.groupScenarios[memberId]?.rules,
        'Keep the platform quiet.',
      );
    },
  );

  test(
    'a solo Scenario rejects both named lookup commands before a turn',
    () async {
      final h = ReprocessHarness();
      addTearDown(h.dispose);
      await h.boot();
      final card = CharacterCard(
        name: 'Night Depot',
        firstMessage: 'The platform lights come on.',
      )..setScenarioCard(true, 'Keep the platform quiet.');
      await h.repo.addCharacter(card);
      await h.chat.setActiveCharacter(card);
      final count = h.chat.messages.length;
      for (final command in ['/search -- timetable', '/wiki -- train']) {
        await h.chat.sendMessage(command);
        expect(h.chat.messages, hasLength(count));
        expect(
          h.chat.guestActivityStatus,
          'Lookups are unavailable for Scenario replies.',
        );
      }
    },
  );
}
