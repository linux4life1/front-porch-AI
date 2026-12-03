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

import 'package:flutter/foundation.dart';
import 'package:drift/drift.dart';
import 'package:front_porch_ai/database/database.dart';

class CharacterFolder {
  final String id;
  String name;
  final String? parentId; // null = top-level folder
  final List<String> characterPaths; // filename-only references (e.g. "Miku_123.png")
  final List<String> groupIds; // group-chat ids (groups have no image key)

  CharacterFolder({
    required this.id,
    required this.name,
    this.parentId,
    List<String>? characterPaths,
    List<String>? groupIds,
  }) : characterPaths = characterPaths ?? [],
       groupIds = groupIds ?? [];

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (parentId != null) 'parentId': parentId,
    'characterPaths': characterPaths,
    'groupIds': groupIds,
  };
}

class FolderService extends ChangeNotifier {
  AppDatabase _db;
  final List<CharacterFolder> _folders = [];

  List<CharacterFolder> get folders => List.unmodifiable(_folders);

  FolderService(this._db) {
    _init();
  }

  void updateDatabase(AppDatabase db) {
    _db = db;
  }

  static String _normalize(String characterPath) {
    final parts = characterPath.split(RegExp(r'[/\\]'));
    return parts.last;
  }

  Future<void> _init() async {
    await _load();
  }

  Future<void> reload() async {
    await _load();
  }

  Future<void> _load() async {
    try {
      final dbFolders = await _db.getAllFolders();
      _folders.clear();

      // library with N characters and M folders did N*M work on every reload.
      final chars = await _db.getAllCharacters();
      final pathsByFolder = <String, List<String>>{};
      for (final c in chars) {
        final fid = c.folderId;
        if (fid != null && c.imagePath != null) {
          (pathsByFolder[fid] ??= <String>[]).add(_normalize(c.imagePath!));
        }
      }

      final dbGroups = await _db.getAllGroups();
      final groupsByFolder = <String, List<String>>{};
      for (final g in dbGroups) {
        final fid = g.folderId;
        if (fid != null) {
          (groupsByFolder[fid] ??= <String>[]).add(g.id);
        }
      }

      for (final f in dbFolders) {
        _folders.add(
          CharacterFolder(
            id: f.id,
            name: f.name,
            parentId: f.parentId,
            characterPaths: pathsByFolder[f.id] ?? const <String>[],
            groupIds: groupsByFolder[f.id] ?? const <String>[],
          ),
        );
      }
      notifyListeners();
    } catch (e) {
      print('Error loading folders: $e');
    }
  }

  Future<CharacterFolder> createFolder(String name, {String? parentId}) async {
    final newId = await _db.insertFolder(FoldersCompanion(name: Value(name), parentId: Value(parentId)));

    final folder = CharacterFolder(id: newId, name: name, parentId: parentId);
    _folders.add(folder);
    notifyListeners();
    return folder;
  }

  Future<void> renameFolder(String folderId, String newName) async {
    final folder = _folders.firstWhere((f) => f.id == folderId);
    folder.name = newName;

    await _db.updateFolder(
      FoldersCompanion(id: Value(folderId), name: Value(newName), updatedAt: Value(DateTime.now())),
    );
    notifyListeners();
  }

  Future<void> deleteFolder(String folderId) async {
    final childIds = _folders.where((f) => f.parentId == folderId).map((f) => f.id).toList();
    for (final childId in childIds) {
      await deleteFolder(childId);
    }

    final chars = await _db.getAllCharacters();
    for (final c in chars) {
      if (c.folderId == folderId) {
        await _db.updateCharacter(
          CharactersCompanion(id: Value(c.id), name: Value(c.name), folderId: const Value(null)),
        );
      }
    }

    final groups = await _db.getAllGroups();
    for (final g in groups) {
      if (g.folderId == folderId) {
        await _db.updateGroupFolderId(g.id, null);
      }
    }

    await _db.deleteFolderById(folderId);
    _folders.removeWhere((f) => f.id == folderId);
    notifyListeners();
  }

  Future<void> addToFolder(String folderId, String characterPath) async {
    final filename = _normalize(characterPath);

    final chars = await _db.getAllCharacters();
    for (final c in chars) {
      if (c.imagePath != null && _normalize(c.imagePath!) == filename) {
        await _db.updateCharacter(
          CharactersCompanion(
            id: Value(c.id),
            name: Value(c.name),
            folderId: Value(folderId),
            updatedAt: Value(DateTime.now()),
          ),
        );
        break;
      }
    }

    await _load();
  }

  Future<void> removeFromFolder(String? folderId, String characterPath) async {
    final filename = _normalize(characterPath);

    final chars = await _db.getAllCharacters();
    for (final c in chars) {
      if (c.imagePath != null && _normalize(c.imagePath!) == filename && (folderId == null || c.folderId == folderId)) {
        await _db.updateCharacter(
          CharactersCompanion(
            id: Value(c.id),
            name: Value(c.name),
            folderId: const Value(null),
            updatedAt: Value(DateTime.now()),
          ),
        );
        break;
      }
    }

    await _load();
  }

  Future<int> moveMany({
    required String? folderId,
    Iterable<String> characterPaths = const [],
    Iterable<String> groupIds = const [],
  }) async {
    final files = {for (final p in characterPaths) _normalize(p)};
    final groups = groupIds.toSet();
    if (files.isEmpty && groups.isEmpty) return 0;
    var moved = 0;
    await _db.transaction(() async {
      if (files.isNotEmpty) {
        final now = DateTime.now();
        for (final c in await _db.getAllCharacters()) {
          final path = c.imagePath;
          if (path == null || !files.remove(_normalize(path))) continue;
          moved++;
          if (c.folderId == folderId) continue;
          await _db.updateCharacter(
            CharactersCompanion(id: Value(c.id), name: Value(c.name), folderId: Value(folderId), updatedAt: Value(now)),
          );
        }
      }
      if (groups.isNotEmpty) {
        for (final g in await _db.getAllGroups()) {
          if (!groups.contains(g.id)) continue;
          moved++;
          if (g.folderId != folderId) {
            await _db.updateGroupFolderId(g.id, folderId);
          }
        }
      }
    });
    await _load();
    return moved;
  }

  Future<void> inheritFolder(String? sourcePath, String? copyPath) async {
    if (sourcePath == null || copyPath == null) return;
    final folder = getFolderForCharacter(sourcePath);
    if (folder == null) return;
    await addToFolder(folder.id, copyPath);
  }

  CharacterFolder? getFolderForCharacter(String characterPath) {
    final filename = _normalize(characterPath);
    for (final folder in _folders) {
      if (folder.characterPaths.contains(filename)) {
        return folder;
      }
    }
    return null;
  }

  Future<void> addGroupToFolder(String folderId, String groupId) async {
    await _db.updateGroupFolderId(groupId, folderId);
    await _load();
  }

  Future<void> removeGroupFromFolder(String? folderId, String groupId) async {
    final folder = getFolderForGroup(groupId);
    if (folder == null) return;
    if (folderId != null && folder.id != folderId) return;
    await _db.updateGroupFolderId(groupId, null);
    await _load();
  }

  CharacterFolder? getFolderForGroup(String groupId) {
    for (final folder in _folders) {
      if (folder.groupIds.contains(groupId)) {
        return folder;
      }
    }
    return null;
  }

  List<String> groupIdsInFolder(String folderId) {
    final folder = _folders.firstWhere(
      (f) => f.id == folderId,
      orElse: () => CharacterFolder(id: '', name: ''),
    );
    return folder.groupIds;
  }

  List<String> groupIdsInFolderRecursive(String folderId) {
    final ids = <String>[...groupIdsInFolder(folderId)];
    for (final child in _folders.where((f) => f.parentId == folderId)) {
      ids.addAll(groupIdsInFolderRecursive(child.id));
    }
    return ids;
  }

  List<String> getCharactersInFolder(String folderId) {
    final folder = _folders.firstWhere(
      (f) => f.id == folderId,
      orElse: () => CharacterFolder(id: '', name: ''),
    );
    return folder.characterPaths;
  }

  List<String> getCharactersInFolderRecursive(String folderId) {
    final paths = <String>[];
    paths.addAll(getCharactersInFolder(folderId));
    for (final child in _folders.where((f) => f.parentId == folderId)) {
      paths.addAll(getCharactersInFolderRecursive(child.id));
    }
    return paths;
  }

  List<CharacterFolder> getSubfolders(String? parentId) {
    return _folders.where((f) => f.parentId == parentId).toList();
  }

  String getFolderPath(String folderId) {
    final folder = _folders.firstWhere(
      (f) => f.id == folderId,
      orElse: () => CharacterFolder(id: '', name: ''),
    );
    if (folder.id.isEmpty) return 'Unknown';
    if (folder.parentId == null) return folder.name;
    return '${getFolderPath(folder.parentId!)} / ${folder.name}';
  }

  Set<String> getUnfolderedCharacterPaths() {
    final folderedPaths = <String>{};
    for (final folder in _folders) {
      folderedPaths.addAll(folder.characterPaths);
    }
    return folderedPaths;
  }
}
