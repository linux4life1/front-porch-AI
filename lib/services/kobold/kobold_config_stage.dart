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

const String kStagedConfigPrefix = 'fpai-';

const String kStagedChatConfig = '${kStagedConfigPrefix}chat.kcpps';

const String kKoboldHost = '127.0.0.1';

const int kKoboldAdminUnloadTimeout = 0;

class KoboldStagedRole {
  const KoboldStagedRole({
    required this.filename,
    required this.path,
    required this.key,
    required this.modelPath,
    required this.kcppsPath,
    required this.expectedModel,
    required this.contextSize,
  });

  final String filename;
  final String path;
  final String key;
  final String modelPath;
  final String kcppsPath;

  final String expectedModel;

  final int? contextSize;
}

Future<File> stageKoboldConfig(String dir, String name, String json) async {
  await Directory(dir).create(recursive: true);
  final target = File(p.join(dir, name));
  try {
    if (await target.exists() && await target.readAsString() == json) {
      return target;
    }
  } on FileSystemException {
    /* no-op */
  }
  final temp = File('${target.path}.tmp');
  await temp.writeAsString(json, flush: true);
  try {
    return await temp.rename(target.path);
  } on FileSystemException {
    if (await target.exists()) await target.delete();
    return temp.rename(target.path);
  }
}

Future<String?> readStagedKoboldConfig(String dir, String name) async {
  final file = File(p.join(dir, name));
  try {
    return await file.readAsString();
  } on FileSystemException catch (e) {
    debugPrint('[Kobold] ${file.path} could not be read: $e');
    return null;
  }
}

bool isAppOwnedKcpps(String path) {
  final name = p.basename(path);
  return name.startsWith(kStagedConfigPrefix) || name == 'fpai_batch_override.kcpps';
}

Future<void> removeLegacyBatchOverride(String binDir) async {
  final file = File(p.join(binDir, 'fpai_batch_override.kcpps'));
  try {
    if (await file.exists()) await file.delete();
  } on FileSystemException catch (e) {
    debugPrint('[Kobold] could not remove ${file.path}: $e');
  }
}
