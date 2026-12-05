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

class LegacyModelGroup {
  final String label;
  final List<String> paths;
  final int bytes;
  const LegacyModelGroup(this.label, this.paths, this.bytes);
}

class LegacyModelCleanup {
  LegacyModelCleanup._();

  static Future<List<LegacyModelGroup>> scan(String root) async {
    final groups = <LegacyModelGroup>[];

    final whisperDir = Directory(p.join(root, 'system', 'whisper_models'));
    if (whisperDir.existsSync()) {
      final paths = <String>[];
      var bytes = 0;
      await for (final e in whisperDir.list(followLinks: false)) {
        if (p.basename(e.path) == 'sherpa') continue;
        paths.add(e.path);
        bytes += await _sizeOf(e);
      }
      if (paths.isNotEmpty && bytes > 0) {
        groups.add(LegacyModelGroup('Old voice-input (Whisper) models', paths, bytes));
      }
    }

    final kokoroDir = p.join(root, 'system', 'kokoro_models');
    final kokoroPaths = <String>[];
    var kokoroBytes = 0;
    for (final name in ['kokoro-v1.0.onnx', 'voices-v1.0.bin']) {
      final f = File(p.join(kokoroDir, name));
      if (f.existsSync()) {
        kokoroPaths.add(f.path);
        kokoroBytes += await f.length();
      }
    }
    if (kokoroPaths.isNotEmpty) {
      groups.add(LegacyModelGroup('Old Kokoro speech model', kokoroPaths, kokoroBytes));
    }

    final piperDir = Directory(p.join(root, 'system', 'piper_voices'));
    if (piperDir.existsSync()) {
      final paths = <String>[];
      var bytes = 0;
      await for (final e in piperDir.list(followLinks: false)) {
        if (e is! File || !e.path.endsWith('.onnx')) continue;
        paths.add(e.path);
        bytes += await e.length();
      }
      if (paths.isNotEmpty) {
        groups.add(LegacyModelGroup('Old Piper voice files', paths, bytes));
      }
    }

    return groups;
  }

  static Future<int> reclaim(String root) async {
    var freed = 0;
    for (final group in await scan(root)) {
      for (final path in group.paths) {
        if (!p.isWithin(root, path)) continue;
        try {
          final type = FileSystemEntity.typeSync(path, followLinks: false);
          if (type == FileSystemEntityType.directory) {
            final dir = Directory(path);
            freed += await _sizeOf(dir);
            await dir.delete(recursive: true);
          } else if (type != FileSystemEntityType.notFound) {
            final f = File(path);
            freed += await f.length();
            await f.delete();
          }
        } catch (_) {
          /* no-op */
        }
      }
    }
    return freed;
  }

  static Future<int> _sizeOf(FileSystemEntity e) async {
    if (e is File) return e.length();
    if (e is Directory) {
      var total = 0;
      try {
        await for (final child in e.list(recursive: true, followLinks: false)) {
          if (child is File) total += await child.length();
        }
      } catch (_) {
        /* no-op */
      }
      return total;
    }
    return 0;
  }
}
