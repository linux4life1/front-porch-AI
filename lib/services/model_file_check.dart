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

class ModelFileCheck {
  static const List<int> _ggufMagic = [0x47, 0x47, 0x55, 0x46];

  static const Duration _readTimeout = Duration(seconds: 10);

  static const String cloudStorageHint =
      'If your models live in OneDrive, iCloud Drive, or Dropbox, the file may '
      'be "online-only" — it looks present in the file browser, but its '
      'contents are not on this device and KoboldCpp cannot open it. '
      'Right-click the models folder and choose "Always keep on this device", '
      'or move your models somewhere outside the synced folder.';

  static Future<String?> validate(String modelPath) async {
    if (modelPath.isEmpty) return null;

    final file = File(modelPath);

    if (!await file.exists()) {
      return 'Model file not found:\n  $modelPath\n'
          'It may have been moved, renamed, or deleted. '
          'Pick the model again in Settings → Backend.';
    }

    RandomAccessFile? handle;
    List<int> header;
    try {
      handle = await file.open(mode: FileMode.read);
      header = await handle.read(_ggufMagic.length).timeout(_readTimeout);
    } on TimeoutException {
      return 'Model file could not be read (timed out):\n  $modelPath\n'
          '$cloudStorageHint';
    } catch (e) {
      return 'Model file could not be read:\n  $modelPath\n  ($e)\n'
          '$cloudStorageHint';
    } finally {
      try {
        await handle?.close();
      } catch (_) {
        /* no-op */
      }
    }

    if (header.length < _ggufMagic.length || !_startsWithMagic(header, _ggufMagic)) {
      return 'Not a valid GGUF model file:\n  $modelPath\n'
          'The file is probably a partial or corrupted download. '
          'Try downloading it again.';
    }

    return null;
  }

  static String explainExitCode2(String modelPath) {
    final target = modelPath.isEmpty ? 'the model file' : modelPath;
    return 'KoboldCpp could not open $target.\n$cloudStorageHint';
  }

  static bool _startsWithMagic(List<int> bytes, List<int> magic) {
    for (var i = 0; i < magic.length; i++) {
      if (bytes[i] != magic[i]) return false;
    }
    return true;
  }
}
