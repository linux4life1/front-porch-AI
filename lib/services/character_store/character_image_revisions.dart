// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../storage/file_publication_lock.dart';

const characterVoiceRevisionDirectory = '.voice-cards';
final characterImageRevisionId = RegExp(r'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$');

class CharacterImageRevisions {
  CharacterImageRevisions(this.directory, {required this.isCommitted, required this.onCleanupError});

  final Directory directory;
  final Future<bool> Function(String revision) isCommitted;
  final void Function(Object error) onCleanupError;
  static const _writing = '.writing-';
  static const _pending = '.pending';
  File get _lock => File('${directory.path}.lock');

  Future<T> publish<T>(String basename, List<int> bytes, Future<T> Function(String path, String revision) commit) async {
    await directory.create(recursive: true);
    return withFilePublicationLock(_lock, () async {
      final revision = const Uuid().v4();
      final stage = Directory(p.join(directory.path, '$_writing$revision'));
      final target = Directory(p.join(directory.path, revision));
      try {
        await stage.create();
        await File(p.join(stage.path, _pending)).writeAsString('', flush: true);
        await File(p.join(stage.path, basename)).writeAsBytes(bytes, flush: true);
        await stage.rename(target.path);
        return await commit(p.join(target.path, basename), revision);
      } finally {
        await _clean(() async {
          if (await stage.exists()) await stage.delete(recursive: true);
          await _settle(target);
        });
      }
    });
  }

  Future<void> recover() async {
    await _clean(() async {
      if (!await directory.exists()) return;
      await withFilePublicationLock(_lock, () async {
        await for (final entry in directory.list(followLinks: false)) {
          if (entry is! Directory) continue;
          final name = p.basename(entry.path);
          await _clean(() async {
            if (characterImageRevisionId.hasMatch(name)) {
              await _settle(entry);
            } else if (name.startsWith(_writing) && characterImageRevisionId.hasMatch(name.substring(_writing.length))) {
              await entry.delete(recursive: true);
            }
          });
        }
      });
    });
  }

  Future<void> _settle(Directory entry) async {
    final marker = File(p.join(entry.path, _pending));
    if (!await marker.exists()) return;
    if (await isCommitted(p.basename(entry.path))) {
      await marker.delete();
    } else {
      await entry.delete(recursive: true);
    }
  }

  Future<void> _clean(Future<void> Function() cleanup) async {
    try {
      await cleanup();
    } catch (error) {
      // A failed database read is inconclusive. Leave the marker for restart.
      onCleanupError(error);
    }
  }
}
