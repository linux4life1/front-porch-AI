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

import 'package:path/path.dart' as p;

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';

class CharacterLibraryFacade {
  CharacterLibraryFacade(this._repo, this._folders, this._storage, [this._groups]);

  final CharacterRepository _repo;
  final FolderService _folders;
  final StorageService _storage;

  final GroupChatRepository? _groups;

  Future<CharacterCard?> _resolve(String id) => _repo.getCharacterCardById(id);

  bool _folderExists(String folderId) => _folders.folders.any((f) => f.id == folderId);

  static String safeFileBase(String name) {
    final base = name.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return base.isEmpty ? 'character' : base;
  }

  Future<Map<String, dynamic>?> createFolder(String name, {String? parentId}) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
    final parent = (parentId != null && parentId.isNotEmpty) ? parentId : null;
    if (parent != null && !_folderExists(parent)) return null;
    final folder = await _folders.createFolder(trimmed, parentId: parent);
    return {'id': folder.id, 'name': folder.name, if (folder.parentId != null) 'parentId': folder.parentId};
  }

  Future<bool> renameFolder(String id, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || !_folderExists(id)) return false;
    await _folders.renameFolder(id, trimmed);
    return true;
  }

  Future<bool> deleteFolder(String id) async {
    if (!_folderExists(id)) return false;
    await _folders.deleteFolder(id);
    return true;
  }

  Future<int> deleteFolderWithCharacters(String id) async {
    if (!_folderExists(id)) return -1;
    final filenames = _folders.getCharactersInFolderRecursive(id).toSet();
    final cards = _repo.characters.where((c) => c.imagePath != null && filenames.contains(p.basename(c.imagePath!))).toList();
    final deleted = await _repo.deleteCharacters(cards, chatsDir: _storage.chatsDir);
    await _folders.deleteFolder(id);
    return deleted;
  }

  Future<int> bulkDelete(List<String> ids) async {
    final cards = <CharacterCard>[];
    var deletedGroups = 0;
    for (final id in ids) {
      if (id.startsWith('group_')) {
        if (_groups?.getById(id) != null) {
          await _groups!.delete(id);
          deletedGroups++;
        }
        continue;
      }
      final card = await _resolve(id);
      if (card != null) cards.add(card);
    }
    final deletedChars = await _repo.deleteCharacters(cards, chatsDir: _storage.chatsDir);
    return deletedChars + deletedGroups;
  }

  Future<bool> moveToFolder(String charId, String? folderId) async {
    if (charId.startsWith('group_')) {
      if (_groups?.getById(charId) == null) return false;
      final target = (folderId != null && folderId.isNotEmpty) ? folderId : null;
      if (target == null) {
        final current = _folders.getFolderForGroup(charId);
        if (current == null) return true; // already at root — idempotent
        await _folders.removeGroupFromFolder(current.id, charId);
        return true;
      }
      if (!_folderExists(target)) return false;
      await _folders.addGroupToFolder(target, charId);
      return true;
    }
    final card = await _resolve(charId);
    if (card == null || card.imagePath == null || card.imagePath!.isEmpty) {
      return false;
    }
    final target = (folderId != null && folderId.isNotEmpty) ? folderId : null;
    if (target == null) {
      final current = _folders.getFolderForCharacter(card.imagePath!);
      if (current == null) return true; // already at root — idempotent success
      await _folders.removeFromFolder(current.id, card.imagePath!);
      return true;
    }
    if (!_folderExists(target)) return false;
    await _folders.addToFolder(target, card.imagePath!);
    return true;
  }

  Future<int> bulkMove(List<String> ids, String? folderId) async {
    final target = (folderId != null && folderId.isNotEmpty) ? folderId : null;
    if (target != null && !_folderExists(target)) return 0;
    final paths = <String>[];
    final groupIds = <String>[];
    for (final id in ids) {
      if (id.startsWith('group_')) {
        if (_groups?.getById(id) != null) groupIds.add(id);
        continue;
      }
      final path = (await _resolve(id))?.imagePath;
      if (path != null && path.isNotEmpty) paths.add(path);
    }
    return _folders.moveMany(folderId: target, characterPaths: paths, groupIds: groupIds);
  }

  Future<Map<String, dynamic>?> duplicate(String charId, {String? newName}) async {
    final card = await _resolve(charId);
    if (card == null) return null;
    final dup = await _repo.duplicateCharacter(card, newNameOverride: newName);
    if (dup == null) return null;
    await _folders.inheritFolder(card.imagePath, dup.imagePath);
    return {'id': dup.dbId, 'name': dup.name};
  }

  Future<({List<int> bytes, String filename})?> exportPng(String charId) async {
    final card = await _repo.getActiveCharacterCardById(charId, includeAvatars: true);
    if (card == null) return null;
    final cover = _repo.coverImageFileFor(card);
    final bytes = await V2CardService().encodeCharacterCardToPngBytes(card, cover?.path ?? card.imagePath);
    return (bytes: bytes, filename: '${safeFileBase(card.name)}.png');
  }

  Future<({String json, String filename})?> exportJson(String charId) async {
    final card = await _repo.getActiveCharacterCardById(charId);
    if (card == null) return null;
    final tmp = File(p.join(Directory.systemTemp.path, 'fpa_export_${DateTime.now().microsecondsSinceEpoch}.json'));
    try {
      await V2CardService().saveCardAsJson(card, tmp.path);
      final json = await tmp.readAsString();
      return (json: json, filename: '${safeFileBase(card.name)}.json');
    } catch (_) {
      return null;
    } finally {
      try {
        if (tmp.existsSync()) await tmp.delete();
      } catch (_) {
        /* no-op */
      }
    }
  }
}
