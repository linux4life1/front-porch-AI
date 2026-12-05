// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Extend a GGUF fixture to the length the real model file has. The unread
// span must stay a hole. On Windows a seek past the end allocates it.

import 'dart:io';

/// Extend [path] to [bytes] without allocating the unread hole.
Future<void> growModelFile(String path, int bytes) async {
  if (Platform.isWindows) {
    final flag = await Process.run('fsutil', ['sparse', 'setflag', path]);
    if (flag.exitCode != 0) {
      throw FileSystemException(
        'could not mark the model file sparse: ${flag.stderr}',
        path,
      );
    }
  }
  final raf = await File(path).open(mode: FileMode.append);
  await raf.truncate(bytes);
  await raf.close();
}
