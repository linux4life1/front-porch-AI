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

import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;

import 'package:front_porch_ai/database/database.dart' show AppDatabase, AppDatabaseGroupQueries, GroupMemberRow;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_repository.dart';
import 'package:front_porch_ai/services/chat/doors/entry/group_member_rows.dart';

class GroupRosterEditor {
  GroupRosterEditor({required this.db, required this.groupsDir});

  final AppDatabase db;
  final Directory groupsDir;

  static const minMembers = 2;

  Directory _removedDir(String groupId) => Directory(path.join(groupsDir.path, groupId, 'removed'));

  Future<String> add({
    required CharacterRepository characters,
    required String groupId,
    required CharacterCard character,
  }) => insertGroupMemberRow(
    db: db,
    groupsDir: groupsDir,
    characters: characters,
    groupId: groupId,
    character: character,
  );

  Future<void> keepCopy(String groupId, GroupMemberRow row) async {
    final dir = _removedDir(groupId);
    await dir.create(recursive: true);
    final avatar = row.avatarFilename;
    if (avatar != null) {
      final src = File(path.join(groupsDir.path, groupId, 'avatars', avatar));
      if (await src.exists()) await src.copy(path.join(dir.path, avatar));
    }
    await File(path.join(dir.path, '${row.id}.json')).writeAsString(jsonEncode(row.toJson()));
  }

  Future<void> discardKept(String groupId, GroupMemberRow row) async {
    final dir = _removedDir(groupId);
    for (final name in [row.avatarFilename, '${row.id}.json']) {
      if (name == null) continue;
      final f = File(path.join(dir.path, name));
      if (await f.exists()) await f.delete();
    }
  }

  Future<GroupMemberRow?> rowOf(String groupId, String mid) async =>
      (await db.getGroupMembers(groupId)).where((r) => r.id == mid).firstOrNull;

  Future<int> count(String groupId) async => (await db.getGroupMembers(groupId)).length;

  Future<bool> remove(String groupId, String mid) async {
    final rows = await db.getGroupMembers(groupId);
    final row = rows.where((r) => r.id == mid).firstOrNull;
    if (row == null || rows.length <= minMembers) return false;
    await keepCopy(groupId, row);
    await deleteGroupMemberRows(
      db: db,
      groupsDir: groupsDir,
      groupId: groupId,
      mid: mid,
      avatarFilename: row.avatarFilename,
    );
    return true;
  }

  Future<List<GroupMemberRow>> removedMembers(String groupId) async {
    final dir = _removedDir(groupId);
    if (!await dir.exists()) return const [];
    final out = <GroupMemberRow>[];
    await for (final f in dir.list()) {
      if (f is! File || !f.path.endsWith('.json')) continue;
      try {
        out.add(GroupMemberRow.fromJson(jsonDecode(await f.readAsString()) as Map<String, dynamic>));
      } catch (e) {
        debugPrint('[Roster] a kept member could not be read: $e');
      }
    }
    out.sort((a, b) => a.name.compareTo(b.name));
    return out;
  }

  Future<void> bringBack(String groupId, GroupMemberRow row) async {
    final dir = _removedDir(groupId);
    final avatar = row.avatarFilename;
    if (avatar != null) {
      final kept = File(path.join(dir.path, avatar));
      if (await kept.exists()) {
        final avDir = Directory(path.join(groupsDir.path, groupId, 'avatars'));
        await avDir.create(recursive: true);
        await kept.copy(path.join(avDir.path, avatar));
        await kept.delete();
      }
    }
    await db.insertGroupMember(row.toCompanion(true).copyWith(groupId: Value(groupId)));
    final json = File(path.join(dir.path, '${row.id}.json'));
    if (await json.exists()) await json.delete();
  }
}
