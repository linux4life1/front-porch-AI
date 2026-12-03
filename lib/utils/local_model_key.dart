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

String localModelKey(String? modelPath, {int? Function(String path)? sizeOf}) {
  final path = modelPath?.trim() ?? '';
  if (path.isEmpty) return '';
  return '${p.basename(path)}#${(sizeOf ?? _fileSize)(path) ?? '?'}';
}

int? _fileSize(String path) {
  try {
    return File(path).lengthSync();
  } on FileSystemException {
    return null;
  }
}

String unknownLocalModelKey(Object episode) => '$_unknown#$episode';

bool namesUnknownLocalModel(String identity) => identity.contains('|$_unknown#');

const String _unknown = '(unknown)';

class LocalModelKeys {
  String? _path;
  Object? _stamp;
  String _key = '';

  String of(String? modelPath, {required Object stamp, int? Function(String path)? sizeOf}) {
    final path = modelPath?.trim() ?? '';
    if (_path == path && _stamp == stamp) return _key;
    _path = path;
    _stamp = stamp;
    return _key = localModelKey(path, sizeOf: sizeOf);
  }
}
