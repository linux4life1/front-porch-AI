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

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;

const kRootDirsToMove = [
  'KoboldManager',
  'chats',
  'worlds',
  'tools',
  'skills',
  'models',
  'koboldcpp_bin',
  'groups',
  'custom_backgrounds',
  'audio',
  'ImageBatches',
];

Future<String?> relocateRootDirectories(String? oldRoot, String newRoot) async {
  if (oldRoot == null) return null;
  if (path.equals(oldRoot, newRoot) || path.isWithin(oldRoot, newRoot)) {
    final reason =
        'The folder you picked is the current data directory or a folder '
        'inside it. Nothing was moved — pick a folder outside the current '
        'one.';
    debugPrint('[Storage] refusing root move to $newRoot: $reason');
    return reason;
  }

  final sources = <Directory>[];
  final targets = <Directory>[];
  for (final dirName in kRootDirsToMove) {
    final oldDir = Directory(path.join(oldRoot, dirName));
    if (!await oldDir.exists()) continue;
    final newDir = Directory(path.join(newRoot, dirName));
    if (await newDir.exists() && !await newDir.list().isEmpty) {
      final reason =
          'The folder you picked already contains data in "$dirName". '
          'Nothing was moved — pick an empty folder, or move the existing '
          '"$dirName" out of the way first.';
      debugPrint('[Storage] refusing root move to $newRoot: $reason');
      return reason;
    }
    sources.add(oldDir);
    targets.add(newDir);
  }

  for (var i = 0; i < sources.length; i++) {
    try {
      await copyDirectoryRecursive(sources[i], targets[i]);
    } catch (e) {
      final name = path.basename(sources[i].path);
      debugPrint('[Storage] copying "$name" to $newRoot failed: $e');
      for (var j = 0; j <= i; j++) {
        try {
          if (await targets[j].exists()) {
            await targets[j].delete(recursive: true);
          }
        } catch (cleanupError) {
          debugPrint(
            '[Storage] could not clean up partial copy '
            '${targets[j].path}: $cleanupError',
          );
        }
      }
      return 'Could not copy "$name" to the new folder ($e). Nothing was '
          'moved — your data is still where it was.';
    }
  }

  for (final source in sources) {
    try {
      await source.delete(recursive: true);
      debugPrint('Relocated ${path.basename(source.path)} to $newRoot (old deleted)');
    } catch (e) {
      debugPrint(
        '[Storage] copied ${path.basename(source.path)} but could not '
        'delete the old copy: $e',
      );
    }
  }
  return null;
}

Future<void> copyDirectoryRecursive(Directory source, Directory destination) async {
  await destination.create(recursive: true);
  await for (final entity in source.list(recursive: false)) {
    final baseName = path.basename(entity.path);
    final newPath = path.join(destination.path, baseName);
    if (entity is File) {
      await entity.copy(newPath);
    } else if (entity is Directory) {
      await copyDirectoryRecursive(entity, Directory(newPath));
    }
  }
}

Future<void> repointCustomBackgroundsAfterRootMove({
  required String oldRoot,
  required String newRoot,
  required List<Map<String, String>> backgrounds,
  required Future<void> Function(String id) remove,
  required Future<void> Function(String id, String name, String filePath) add,
}) async {
  final moved = backgrounds.where((bg) => path.isWithin(oldRoot, bg['filePath'] ?? '')).isNotEmpty;
  if (!moved) return;
  for (final bg in backgrounds) {
    await remove(bg['id'] ?? '');
  }
  for (final bg in backgrounds) {
    final filePath = bg['filePath'] ?? '';
    await add(
      bg['id'] ?? '',
      bg['name'] ?? '',
      path.isWithin(oldRoot, filePath) ? path.join(newRoot, path.relative(filePath, from: oldRoot)) : filePath,
    );
  }
}

class RootRelocationGate {
  bool isMoving = false;
  Completer<void>? _completion;
  Future<void> get settled => _completion?.future ?? Future<void>.value();
  final Set<String? Function()> blockers = {};

  String? get refusal {
    if (isMoving) return 'A data directory move is already in progress.';
    for (final blocker in blockers) {
      final refusal = blocker();
      if (refusal != null) return refusal;
    }
    return null;
  }

  Future<String?> move(Future<String?> Function() relocate) async {
    final blocked = refusal;
    if (blocked != null) return blocked;
    isMoving = true;
    _completion = Completer<void>();
    try {
      return await relocate();
    } finally {
      isMoving = false;
      _completion!.complete();
      _completion = null;
    }
  }
}
