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
import 'package:front_porch_ai/models/hf_model.dart';
import 'package:front_porch_ai/utils/gguf_split.dart';

class LocalModelInfo {
  final String path;

  final String filename;

  final int sizeBytes;

  final DateTime modified;

  final QuantType quantType;

  final double? paramCountB;

  final String? architecture;

  final int? kvBytesPerToken;

  double get sizeMb => sizeBytes / (1024 * 1024);

  double get sizeGb => sizeMb / 1024;

  String get sizeDisplay {
    if (sizeGb >= 1.0) {
      return '${sizeGb.toStringAsFixed(2)} GB';
    }
    return '${sizeMb.toStringAsFixed(1)} MB';
  }

  String get paramDisplay {
    if (paramCountB == null) return 'Unknown';
    if (paramCountB! >= 1.0) {
      return '${paramCountB!.toStringAsFixed(0)}B';
    }
    return '${(paramCountB! * 1000).toStringAsFixed(0)}M';
  }

  int get estimatedVramMb => sizeBytes ~/ (1024 * 1024);

  factory LocalModelInfo.fromEntity(FileSystemEntity entity) {
    final stat = entity.statSync();
    final filename = entity.path.split(Platform.pathSeparator).last;

    return LocalModelInfo(
      path: entity.path,
      filename: filename,
      sizeBytes: GgufSplit.totalBytes(entity.path, plainSize: stat.size),
      modified: stat.modified,
      kvBytesPerToken: null, // Will be populated by GGUFParser if needed
    );
  }

  LocalModelInfo({
    required this.path,
    required this.filename,
    required this.sizeBytes,
    required this.modified,
    this.paramCountB,
    this.architecture,
    this.kvBytesPerToken,
  }) : quantType = QuantType.fromFilename(filename);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LocalModelInfo && other.path == path;
  }

  @override
  int get hashCode => path.hashCode;

  @override
  String toString() => 'LocalModelInfo($filename, $sizeDisplay, $quantType)';
}
