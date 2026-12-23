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

import 'package:path/path.dart' as p;

import 'waifu_review.dart';

import 'package:front_porch_ai/services/opencode/opencode.dart';
import 'package:front_porch_ai/services/waifu/waifu_session.dart';

Iterable<WaifuPatch> waifuToolPatches(OpenCodeToolEvent event, String root) sync* {
  if (!event.ok || event.pending) return;
  String relative(String path) => p.isAbsolute(path) ? p.relative(path, from: root) : path;
  if (event.name == 'apply_patch' || event.name == 'patch') {
    final files = event.metadata['files'];
    if (files is List) {
      for (final file in files) {
        if (file case {'patch': final String patch}) {
          final map = file;
          final path = map['relativePath'] ?? map['filePath'];
          if (path is String && path.isNotEmpty) yield WaifuPatch(relative(path), patch, snapshot: false);
        }
      }
    }
    return;
  }
  if (!const {'write', 'edit', 'multiedit'}.contains(event.name)) return;
  final path = event.input['filePath'] ?? event.metadata['filepath'];
  final patch = event.metadata['diff'] ?? event.metadata['patch'];
  if (path is String && path.isNotEmpty && patch is String && patch.isNotEmpty) {
    yield WaifuPatch(relative(path), patch, snapshot: false);
  }
}

Iterable<WaifuWriteRecord> waifuToolChanges(OpenCodeToolEvent event, String root) sync* {
  if (!event.ok || event.pending) return;
  String display(String path) => p.isAbsolute(path) ? p.relative(path, from: root) : path;
  String clip(String text) => text.length > 1200 ? '${text.substring(0, 1200)}…' : text;
  if (event.name == 'apply_patch' || event.name == 'patch') {
    final files = event.metadata['files'];
    if (files is! List) return;
    for (final file in files.whereType<Map>()) {
      final path = file['relativePath'] ?? file['filePath'];
      if (path is! String || path.isEmpty) continue;
      final lines = (file['patch']?.toString() ?? '').split('\n');
      String changes(String mark) => clip(lines.where((s) => s.startsWith(mark) && !s.startsWith(mark * 3)).map((s) => s.substring(1)).join('\n'));
      yield WaifuWriteRecord(relativePath: display(path), before: changes('-'), after: changes('+'));
    }
    return;
  }
  if (!const {'write', 'edit', 'multiedit'}.contains(event.name)) return;
  final input = event.input;
  final path = input['filePath'] ?? event.metadata['filepath'];
  if (path is! String || path.isEmpty) return;
  final edits = input['edits'];
  final parts = edits is List ? edits.whereType<Map>() : [input];
  final before = parts.map((e) => e['oldString'] ?? '').join('\n');
  final after = parts.map((e) => e['newString'] ?? e['content'] ?? '').join('\n');
  yield WaifuWriteRecord(relativePath: display(path), before: clip(before), after: clip(after));
}

List<String> waifuTurnTouchedPaths(Iterable<WaifuWriteRecord> writes) {
  final seen = <String>{};
  final out = <String>[];
  for (final rec in writes) {
    final path = rec.relativePath.trim();
    if (path.isEmpty || !seen.add(path)) continue;
    out.add(path);
  }
  return out;
}

String waifuTurnReceiptHeadline(Iterable<WaifuWriteRecord> writes, {required String name}) {
  final paths = waifuTurnTouchedPaths(writes);
  if (paths.isEmpty) return '';
  if (paths.length == 1) return '$name changed ${paths.single}';
  return '$name changed ${paths.length} files';
}

String waifuTurnVerifyLine(Iterable<String> paths) {
  final seen = <String>{};
  final out = <String>[];
  for (final raw in paths) {
    final path = raw.trim();
    if (path.isEmpty || !seen.add(path)) continue;
    out.add(path);
  }
  if (out.isEmpty) return '';
  return 'Verified: ${out.join(', ')}';
}

bool waifuTurnReceiptVisible({WaifuWriteRecord? lastWrite, Iterable<WaifuWriteRecord> writes = const []}) =>
    lastWrite != null || waifuTurnTouchedPaths(writes).isNotEmpty;
