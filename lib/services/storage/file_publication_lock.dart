// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

final _publications = <String, Future<void>>{};

/// Serialize writers in this isolate and across app processes. Keep the lock
/// file in place so recovery and subsequent writers always lock the same file.
Future<T> withFilePublicationLock<T>(File file, Future<T> Function() action, {String? busyMessage}) async {
  final key = p.normalize(file.absolute.path);
  final previous = _publications[key];
  if (previous != null && busyMessage != null) throw StateError(busyMessage);
  final finished = Completer<void>();
  _publications[key] = finished.future;
  try {
    await previous;
    final lock = await file.open(mode: FileMode.append);
    try {
      try {
        await lock.lock(busyMessage == null ? FileLock.blockingExclusive : FileLock.exclusive);
      } on FileSystemException {
        if (busyMessage != null) throw StateError(busyMessage);
        rethrow;
      }
      return await action();
    } finally {
      await lock.close();
    }
  } finally {
    if (identical(_publications[key], finished.future)) _publications.remove(key);
    finished.complete();
  }
}
