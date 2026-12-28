// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/database/character_voice_receipts.dart';
import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/models/group_chat.dart';
import 'package:front_porch_ai/services/group_member_card_save.dart';
import 'package:front_porch_ai/services/group_member_values.dart';
import 'package:front_porch_ai/services/group_chat_repository.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/web/facade/group_member_edit.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late File file;
  late StorageService storage;
  late AppDatabase db;
  late GroupChatRepository groups;
  late GroupChat group;
  const id = 'zonos-ref-01234567-89ab-4def-9012-3456789abcde';
  const key = 'member-edit-test';
  setUp(() async {
    final root = await Directory.systemTemp.createTemp('member-voice-');
    storage = StorageService.sandbox(root.path);
    await storage.initialized;
    file = File('${root.path}/group.sqlite');
    db = AppDatabase.forReunification(file);
    groups = GroupChatRepository(storage, db);
    addTearDown(() async {
      groups.dispose();
      await db.close();
      storage.dispose();
      await root.delete(recursive: true);
    });
    group = GroupChat(id: 'g', name: 'Lantern');
    await groups.save(group);
    await db.into(db.groupMembers).insert(GroupMembersCompanion.insert(id: 'm', groupId: 'g', name: 'Keeper'));
  });

  test('a failed private prompt write cannot acknowledge the voice or hide a retry', () async {
    final editor = GroupMemberEdit(db, storage, null, null, groups);
    Future<bool> save() => CharacterVoiceSave(db, key, id, expectedVoice: '').run(
      () => editor.update('g', 'm', {
        'ttsVoice': id,
        'groupValues': {'systemPrompt': 'Speak softly.', 'note': 'Watch for the boat.'},
      }),
    );
    await db.customStatement("CREATE TRIGGER refuse_note BEFORE UPDATE ON groups BEGIN SELECT RAISE(ABORT, 'storage unavailable'); END");
    await expectLater(save(), throwsA(predicate((error) => error.toString().contains('storage unavailable'))));
    final other = AppDatabase.forReunification(file);
    addTearDown(other.close);
    expect(await other.characterVoiceReceipt(key), isNull);
    expect((await other.getGroupMembers('g')).single.ttsVoice, isNull);
    expect(group.characterSystemPrompts['m'], isNull);
    expect(group.characterAuthorNotes['m'], isNull);
    await db.customStatement('DROP TRIGGER refuse_note');
    await other.customStatement('UPDATE groups SET character_system_prompts = ? WHERE id = ?', ['{"other":"Keep this."}', 'g']);
    expect(await save(), isTrue);
    expect((await other.characterVoiceReceipt(key))?.voice, id);
    expect((await other.getGroupMembers('g')).single.ttsVoice, id);
    expect((await other.getGroupById('g'))?.characterSystemPrompts, contains('Speak softly.'));
    expect((await other.getGroupById('g'))?.characterAuthorNotes, contains('Watch for the boat.'));
    expect((await other.getGroupById('g'))?.characterSystemPrompts, contains('Keep this.'));
    expect(group.characterSystemPrompts['m'], 'Speak softly.');
    expect(group.characterAuthorNotes['m']?.note, 'Watch for the boat.');
  });

  test('live desktop notes and feelings wait for the member card transaction to commit', () async {
    const changes = GroupMemberValues(systemPrompt: 'Use the bell.', note: 'High tide.', feelings: {'partner': 15});
    final card = CharacterCard(name: 'Keeper', ttsVoice: id)..dbId = 'm';
    Future<void> save() async {
      final publish = await CharacterVoiceSave(db, key, id, expectedVoice: '').run(
        () => db.transaction(() async {
          final publish = await groups.stageMemberValues(group, 'm', changes);
          expect(groupMemberValuesOf(group, 'm'), const GroupMemberValues());
          await saveGroupMemberCard(db, card);
          return publish;
        }),
      );
      publish();
    }

    await db.customStatement("CREATE TRIGGER refuse_card BEFORE UPDATE ON group_members BEGIN SELECT RAISE(ABORT, 'member unavailable'); END");
    await expectLater(save(), throwsA(predicate((error) => error.toString().contains('member unavailable'))));
    expect((await db.getGroupById('g'))?.characterSystemPrompts, isNot(contains('Use the bell.')));
    expect(await db.characterVoiceReceipt(key), isNull);
    expect(groupMemberValuesOf(group, 'm'), const GroupMemberValues());
    await db.customStatement('DROP TRIGGER refuse_card');
    await save();
    expect(groupMemberValuesOf(group, 'm'), changes);
    expect((await db.characterVoiceReceipt(key))?.voice, id);
    await groups.reload();
    expect(groupMemberValuesOf(groups.getById('g')!, 'm'), changes);
  });
}
