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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/pages/home/cards/library_drag_payload.dart';
import 'package:front_porch_ai/utils/utils.dart';

enum LibraryPickMode { none, select, organize }

class LibrarySelection extends ChangeNotifier {
  LibraryPickMode _mode = LibraryPickMode.none;
  final Set<String> characterIds = {};
  final Set<String> groupIds = {};
  String? _anchor;
  int _dragCount = 0;
  bool _dragsPicks = false;
  bool _dragCalledOff = false;

  bool get isSelecting => _mode == LibraryPickMode.select;
  bool get isOrganizing => _mode == LibraryPickMode.organize;
  bool get picking => _mode != LibraryPickMode.none;
  bool get isEmpty => characterIds.isEmpty && groupIds.isEmpty;

  int get dragCount => _dragCalledOff ? 0 : _dragCount;

  bool get dragsPicks => _dragsPicks && !_dragCalledOff;

  bool get dragCalledOff => _dragCalledOff;

  void _clear() {
    characterIds.clear();
    groupIds.clear();
    _anchor = null;
  }

  void toggleSelectMode() => _toggleMode(LibraryPickMode.select);
  void toggleOrganizeMode() => _toggleMode(LibraryPickMode.organize);

  void _toggleMode(LibraryPickMode mode) {
    _mode = _mode == mode ? LibraryPickMode.none : mode;
    if (_mode == LibraryPickMode.none) _clear();
    notifyListeners();
  }

  void cancel() {
    _mode = LibraryPickMode.none;
    _resetDrag();
    _clear();
    notifyListeners();
  }

  void escape() {
    if (_dragCount > 0 && !_dragCalledOff) {
      _dragCalledOff = true;
      notifyListeners();
      return;
    }
    cancel();
  }

  void selectNone() {
    _clear();
    notifyListeners();
  }

  void selectAll(Set<String> characters, Set<String> groups) {
    if (characters.isEmpty && groups.isEmpty) return;
    if (!picking) _mode = LibraryPickMode.select;
    characterIds.addAll(characters);
    groupIds.addAll(groups);
    notifyListeners();
  }

  void toggle(String key, {required bool group}) {
    final set = group ? groupIds : characterIds;
    _anchor = key;
    if (set.remove(key)) {
      if (isEmpty) _mode = LibraryPickMode.none;
    } else {
      set.add(key);
      if (!picking) _mode = LibraryPickMode.select;
    }
    notifyListeners();
  }

  void addRange(String key, {required bool group, required List<String> order, required Set<String> groupKeys}) {
    final from = _anchor == null ? -1 : order.indexOf(_anchor!);
    final to = order.indexOf(key);
    if (from < 0 || to < 0) {
      (group ? groupIds : characterIds).add(key);
      _anchor = key;
      if (!picking) _mode = LibraryPickMode.select;
      notifyListeners();
      return;
    }
    final lo = from < to ? from : to;
    final hi = from < to ? to : from;
    for (final k in order.sublist(lo, hi + 1)) {
      (groupKeys.contains(k) ? groupIds : characterIds).add(k);
    }
    if (!picking) _mode = LibraryPickMode.select;
    notifyListeners();
  }

  void replace(Set<String> characters, Set<String> groups, [String? anchor]) {
    characterIds
      ..clear()
      ..addAll(characters);
    groupIds
      ..clear()
      ..addAll(groups);
    _anchor = anchor;
    if (!picking && !isEmpty) _mode = LibraryPickMode.select;
    notifyListeners();
  }

  LibraryDragPayload get payload => LibraryDragPayload(characterIds: {...characterIds}, groupIds: {...groupIds});

  void beginDrag(int count, {required bool picks}) {
    _dragCount = count;
    _dragsPicks = picks;
    _dragCalledOff = false;
    notifyListeners();
  }

  void endDrag() {
    if (_dragCount == 0 && !_dragsPicks && !_dragCalledOff) return;
    _resetDrag();
    notifyListeners();
  }

  void _resetDrag() {
    _dragCount = 0;
    _dragsPicks = false;
    _dragCalledOff = false;
  }

  Future<int> moveTo(String? folderId, {required FolderService folders, required List<CharacterCard> library}) async {
    final moved = await _move(characterIds, groupIds, folderId, folders, library);
    cancel();
    return moved;
  }

  Future<int?> drop(
    Object item,
    String? folderId, {
    required FolderService folders,
    required List<CharacterCard> library,
  }) async {
    final calledOff = _dragCalledOff;
    endDrag();
    if (calledOff) return null;
    switch (item) {
      case LibraryDragPayload(characterIds: final carried, groupIds: final carriedGroups):
        final moved = await _move(carried, carriedGroups, folderId, folders, library);
        cancel();
        return moved;
      case CharacterCard(:final imagePath?):
        return folders.moveMany(folderId: folderId, characterPaths: [imagePath]);
      case GroupChat(:final id):
        return folders.moveMany(folderId: folderId, groupIds: [id]);
      default:
        return null;
    }
  }

  Future<int> _move(
    Set<String> characters,
    Set<String> groups,
    String? folderId,
    FolderService folders,
    List<CharacterCard> library,
  ) {
    final byKey = <String, CharacterCard>{};
    for (final c in library) {
      byKey.putIfAbsent(c.stableGroupId, () => c);
    }
    return folders.moveMany(
      folderId: folderId,
      characterPaths: [for (final key in characters) ?byKey[key]?.imagePath],
      groupIds: {...groups},
    );
  }
}
