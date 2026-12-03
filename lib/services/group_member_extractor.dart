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

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/character_repository.dart';
import 'package:front_porch_ai/services/folder_service.dart';
import 'package:front_porch_ai/services/group_chat_repository.dart';
import 'package:front_porch_ai/services/storage_service.dart';

class GroupMemberExtractor {
  GroupMemberExtractor(this._groups, this._storage, this._repo, this._folders);

  final GroupChatRepository _groups;
  final StorageService _storage;
  final CharacterRepository _repo;

  final FolderService? _folders;

  Future<int> extract(String groupId) async {
    final members = await _groups.getMembersForGroup(groupId);
    final copies = <String>[];
    var extracted = 0;
    for (final m in members) {
      try {
        final name = m.avatarFilename;
        if (name == null) continue;
        final avatar = p.join(_storage.groupsDir.path, groupId, 'avatars', name);
        if (!await File(avatar).exists()) continue;
        final copy = await _repo.duplicateCharacter(m.toCharacterCard(resolvedImagePath: avatar));
        if (copy == null) continue;
        extracted++;
        final path = copy.imagePath;
        if (path != null) copies.add(path);
      } catch (e) {
        debugPrint('[Extract] Failed to extract ${m.name}: $e');
      }
    }
    final folder = _folders?.getFolderForGroup(groupId);
    if (folder != null && copies.isNotEmpty) {
      await _folders!.moveMany(folderId: folder.id, characterPaths: copies);
    }
    return extracted;
  }
}
