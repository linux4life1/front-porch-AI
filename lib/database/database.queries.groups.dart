// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Group, group-member, folder, and persona queries.

part of 'database.dart';

extension AppDatabaseGroupQueries on AppDatabase {
  Future<List<Group>> getAllGroups() => (select(groups)..where((g) => g.deletedAt.isNull())).get();

  Future<Group?> getGroupById(String id) => (select(groups)..where((g) => g.id.equals(id))).getSingleOrNull();

  Future<int> insertGroup(GroupsCompanion group) async {
    final result = await into(groups).insert(group);
    await bumpSyncVersion();
    return result;
  }

  Future<bool> updateGroup(GroupsCompanion group) async {
    final rows = await (update(groups)..where((g) => g.id.equals(group.id.value))).write(group);
    await bumpSyncVersion();
    return rows > 0;
  }

  Future<void> updateGroupFolderId(String id, String? folderId) async {
    await (update(groups)..where((g) => g.id.equals(id))).write(GroupsCompanion(folderId: Value(folderId), updatedAt: Value(DateTime.now())));
    await bumpSyncVersion();
  }

  Future<void> _cascadeGroupSessions(String groupId) async {
    final groupSessions = await (select(sessions)..where((s) => s.groupId.equals(groupId))).get();
    for (final s in groupSessions) {
      await deleteSessionById(s.id);
    }
  }

  Future<int> deleteGroupById(String id) => transaction(() async {
    await checkGroupVoiceActivations(id);
    await _cascadeGroupSessions(id);

    await customStatement('DELETE FROM group_members WHERE group_id = ?', [id]);

    final count = await (delete(groups)..where((g) => g.id.equals(id))).go();
    await bumpSyncVersion();
    return count;
  });

  Future<int> softDeleteGroupById(String id) => transaction(() async {
    await checkGroupVoiceActivations(id);
    await _cascadeGroupSessions(id);

    await customStatement('DELETE FROM group_members WHERE group_id = ?', [id]);

    final now = DateTime.now();
    final count = await (update(groups)..where((g) => g.id.equals(id))).write(GroupsCompanion(deletedAt: Value(now), updatedAt: Value(now)));
    await bumpSyncVersion();
    return count;
  });

  Future<List<GroupMemberRow>> getGroupMembers(String groupId) => (select(groupMembers)..where((m) => m.groupId.equals(groupId))).get();

  Future<int> insertGroupMember(GroupMembersCompanion member) async {
    final result = await into(groupMembers).insert(member);
    await bumpSyncVersion();
    return result;
  }

  Future<void> updateGroupMember(GroupMembersCompanion member) => transaction(() async {
    final id = member.id.value;
    await checkCharacterVoiceActivation('member:$id', CharacterVoiceSave.current?.operation, lockWriter: true);
    await (update(groupMembers)..where((m) => m.id.equals(id))).write(member);
    await bumpSyncVersion();
  });

  Future<int> deleteGroupMember(String memberId) => transaction(() async {
    await checkCharacterVoiceActivation('member:$memberId', null, lockWriter: true);
    final count = await (delete(groupMembers)..where((m) => m.id.equals(memberId))).go();
    await bumpSyncVersion();
    return count;
  });

  Future<List<Folder>> getAllFolders() => (select(folders)..where((f) => f.deletedAt.isNull())).get();

  Future<String> insertFolder(FoldersCompanion folder) async {
    final id = folder.id.present ? folder.id.value : _uuid.v4();
    folder = folder.copyWith(id: Value(id));
    await into(folders).insert(folder);
    await bumpSyncVersion();
    return id;
  }

  Future<int> deleteFolderById(String id) async {
    final count = await (delete(folders)..where((f) => f.id.equals(id))).go();
    await bumpSyncVersion();
    return count;
  }

  Future<void> updateFolder(FoldersCompanion folder) async {
    await (update(folders)..where((f) => f.id.equals(folder.id.value))).write(folder);
    await bumpSyncVersion();
  }

  Future<List<Persona>> getAllPersonas() => (select(personas)..where((p) => p.deletedAt.isNull())).get();

  Future<int> insertPersona(PersonasCompanion persona) async {
    final result = await into(personas).insert(persona);
    await bumpSyncVersion();
    return result;
  }

  Future<bool> updatePersona(PersonasCompanion persona) async {
    final result = await update(personas).replace(persona);
    await bumpSyncVersion();
    return result;
  }

  Future<int> deletePersonaById(String id) async {
    final count = await (delete(personas)..where((p) => p.id.equals(id))).go();
    await bumpSyncVersion();
    return count;
  }

  Future<void> setActivePersona(String id) async {
    await transaction(() async {
      await (update(personas)).write(const PersonasCompanion(isActive: Value(false)));
      await (update(personas)..where((p) => p.id.equals(id))).write(const PersonasCompanion(isActive: Value(true)));
    });
    await bumpSyncVersion();
  }
}
