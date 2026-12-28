// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../../database/database.dart';
import '../../database/character_image_revision_receipts.dart';
import '../storage/file_publication_lock.dart';

const characterVoiceRevisionDirectory = '.voice-cards';
final characterImageRevisionId = RegExp(r'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$');

class CharacterImageRevisions {
  CharacterImageRevisions(this.directory, {required this.db, required this.onCleanupError});

  final Directory directory;
  final AppDatabase db;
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
          await _prune(only: basename);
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
        await _prune();
      });
    });
  }

  // A legacy portrait stays readable for older open editors. Keep proof of
  // the exact file we replaced so deletion cannot unlink a reused filename.
  File _legacyMarker(String id) => File(p.join(directory.parent.path, '.voice-card-legacy-${sha256.convert(id.codeUnits)}'));

  Future<void> rememberLegacy(String id, File original, String basename, List<int> bytes) => _clean(() async {
    if (!p.equals(original.absolute.path, p.join(directory.parent.absolute.path, basename))) return;
    await _legacyMarker(id).writeAsString('$basename\n${sha256.convert(bytes)}', flush: true);
  });

  Future<void> pruneDeleted(String basename, String? id) => _clean(
    () => withFilePublicationLock(_lock, () async {
      await _prune(only: basename);
      if (id == null) return;
      final marker = _legacyMarker(id);
      if (!await marker.exists()) return;
      final proof = await marker.readAsLines();
      if (proof.length != 2 || proof.first != basename || p.basename(basename) != basename) return;
      final legacy = File(p.join(directory.parent.path, basename));
      final active = await db.liveCharacterImages();
      if (!active.any((path) => p.posix.basename(path) == basename) &&
          await FileSystemEntity.type(legacy.path, followLinks: false) == FileSystemEntityType.file &&
          (await sha256.bind(legacy.openRead()).first).toString() == proof.last) {
        await legacy.delete();
      }
      await marker.delete();
    }),
  );

  // Keep one superseded snapshot per active filename for readers that acquired
  // the old path just before publication. Only operate on our receipted UUIDs.
  // A crash after unlink leaves a receipt that the next startup can retire.
  Future<void> _prune({String? only}) async {
    final active = await db.liveCharacterImages();
    final names = active.map((path) => p.posix.basename(path)).toSet();
    final retained = <String>{};
    for (final revision in await db.newestCharacterImageRevisions()) {
      if (!characterImageRevisionId.hasMatch(revision)) continue;
      final dir = Directory(p.join(directory.path, revision));
      final type = await FileSystemEntity.type(dir.path, followLinks: false);
      if (type == FileSystemEntityType.notFound) {
        await db.forgetCharacterImageRevision(revision);
        continue;
      }
      if (type != FileSystemEntityType.directory) continue;
      if (only != null && !await File(p.join(dir.path, only)).exists()) continue;
      final entries = await dir.list(followLinks: false).take(2).toList();
      // A shutdown can interrupt pruning between unlinking the PNG and
      // removing its directory. Startup can finish that operation safely.
      if (entries.isEmpty) {
        await dir.delete();
        await db.forgetCharacterImageRevision(revision);
        continue;
      }
      if (entries.length != 1 || entries.single is! File) continue;
      final png = entries.single as File;
      final name = p.basename(png.path);
      if (!name.toLowerCase().endsWith('.png') || (only != null && only != name)) continue;
      if (active.contains('$characterVoiceRevisionDirectory/$revision/$name')) continue;
      if (names.contains(name) && retained.add(name)) continue;
      await png.delete();
      await dir.delete();
      await db.forgetCharacterImageRevision(revision);
    }
  }

  Future<void> _settle(Directory entry) async {
    final marker = File(p.join(entry.path, _pending));
    if (!await marker.exists()) return;
    if (await db.hasCommittedCharacterImageRevision(p.basename(entry.path))) {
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
