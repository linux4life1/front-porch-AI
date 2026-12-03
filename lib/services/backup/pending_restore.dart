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

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/services/backup/backup_manifest.dart';
import 'package:front_porch_ai/services/backup/restore_applier.dart';
import 'package:front_porch_ai/services/backup/settings_snapshot.dart';
import 'package:front_porch_ai/services/backup/snapshot_files.dart';

enum PendingRestoreKind { full, snapshot, settings }

class PendingRestore {
  const PendingRestore(this.kind, this.staged, this.created, {this.withFiles = false});

  final PendingRestoreKind kind;

  final bool withFiles;

  final DateTime staged;

  final DateTime created;

  static const String _marker = 'pending.json';
  static const String _archiveName = 'pending.fpbackup';
  static const String _settingsName = 'settings.json';
  static const String _snapshotName = 'snapshot.db';
  static const String _filesName = 'files.json';

  static RestoreOutcome? lastOutcome;

  static Directory dirFor(String root) => Directory(p.join(root, 'KoboldManager', 'restore'));

  static String filesListIn(String root) => p.join(dirFor(root).path, _filesName);

  static Future<({String root, String dbFile})> startupLayout(SharedPreferences prefs, {required bool nightly}) async {
    final saved = prefs.getString(nightly ? 'root_path_beta' : 'root_path');
    final root =
        saved ??
        p.join((await getApplicationDocumentsDirectory()).path, nightly ? 'FrontPorchAI-Beta' : 'FrontPorchAI');
    final dbName = nightly ? 'front_porch_beta.db' : 'front_porch.db';
    return (root: root, dbFile: p.join(root, 'KoboldManager', dbName));
  }

  static Future<PendingRestore?> read(String root) async {
    final marker = File(p.join(dirFor(root).path, _marker));
    try {
      if (!await marker.exists()) return null;
      final doc = jsonDecode(await marker.readAsString()) as Map;
      return PendingRestore(
        PendingRestoreKind.values.firstWhere((k) => k.name == doc['kind'], orElse: () => PendingRestoreKind.settings),
        DateTime.parse('${doc['staged']}').toLocal(),
        DateTime.parse('${doc['created']}').toLocal(),
        withFiles: doc['files'] == true,
      );
    } catch (e) {
      debugPrint('[Restore] pending restore marker unreadable: $e');
      return null;
    }
  }

  static Future<void> cancel(String root) async {
    final dir = dirFor(root);
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  static Future<void> _writeMarker(
    Directory dir,
    PendingRestoreKind kind,
    DateTime created, {
    bool files = false,
  }) async {
    final tmp = File(p.join(dir.path, '$_marker.tmp'));
    await tmp.writeAsString(
      jsonEncode({
        'kind': kind.name,
        'staged': DateTime.now().toUtc().toIso8601String(),
        'created': created.toUtc().toIso8601String(),
        'files': files,
      }),
      flush: true,
    );
    await tmp.rename(p.join(dir.path, _marker));
  }

  static Future<Directory> _freshDir(String root) async {
    await cancel(root);
    return dirFor(root).create(recursive: true);
  }

  static Future<void> stageSettings(String root, File? settings, DateTime created, {File? files}) async {
    if (settings == null && files == null) {
      throw const FormatException('that snapshot has no settings or files');
    }
    await _check(settings, files);
    final dir = await _freshDir(root);
    await _copyExtras(dir, settings, files);
    await _writeMarker(dir, PendingRestoreKind.settings, created, files: files != null);
  }

  static Future<void> stageSnapshot(String root, File database, File? settings, DateTime created, {File? files}) async {
    await _check(settings, files);
    final dir = await _freshDir(root);
    await database.copy(p.join(dir.path, _snapshotName));
    await _copyExtras(dir, settings, files);
    await _writeMarker(dir, PendingRestoreKind.snapshot, created, files: files != null);
  }

  static Future<void> _check(File? settings, File? files) async {
    if (settings != null) {
      SettingsSnapshot.decode(await settings.readAsString());
    }
    if (files != null) await SnapshotFiles.readList(files.path);
  }

  static Future<void> _copyExtras(Directory dir, File? settings, File? files) async {
    if (settings != null) {
      await settings.copy(p.join(dir.path, _settingsName));
    }
    if (files != null) await files.copy(p.join(dir.path, _filesName));
  }

  static Future<BackupManifest> stageFull(
    String root,
    File archive, {
    required int currentSchema,
    bool move = false,
  }) async {
    final manifest = await inspect(archive);
    final refusal = manifest.refusal(currentSchema: currentSchema);
    if (refusal != null) throw FormatException(refusal);
    final dir = await _freshDir(root);
    final target = p.join(dir.path, _archiveName);
    if (move) {
      await archive.rename(target);
    } else {
      await archive.copy(target);
    }
    await _writeMarker(dir, PendingRestoreKind.full, manifest.created);
    return manifest;
  }

  static Future<BackupManifest> inspect(File archive) async {
    final input = InputFileStream(archive.path);
    try {
      final zip = ZipDecoder().decodeStream(input);
      final manifestEntry = zip.findFile(BackupManifest.entryName);
      if (manifestEntry == null || zip.findFile(BackupManifest.databaseEntry) == null) {
        throw const FormatException('That file is not a Front Porch backup.');
      }
      return BackupManifest.decode(utf8.decode(manifestEntry.readBytes()!));
    } on FormatException {
      rethrow;
    } catch (e) {
      debugPrint('[Restore] could not read backup: $e');
      throw const FormatException('That file is not a Front Porch backup.');
    } finally {
      await input.close();
    }
  }

  static Future<void> applyAtStartup({
    required String root,
    required String dbFile,
    required SharedPreferences prefs,
    required bool nightly,
    int? currentSchema,
    DateTime Function()? now,
  }) async {
    final pending = await read(root);
    if (pending == null) return;
    final dir = dirFor(root);
    final applier = RestoreApplier(
      root: root,
      dbFile: dbFile,
      prefs: prefs,
      nightly: nightly,
      currentSchema: currentSchema,
      now: now,
    );
    try {
      await applier.takeSafetyCopy();
      if (pending.kind == PendingRestoreKind.full) {
        await applier.applyFull(
          File(p.join(dir.path, _archiveName)),
          Directory(p.join(dir.path, 'staging')),
          (rel) => safeTarget(root, rel),
        );
      } else {
        final database = pending.kind == PendingRestoreKind.snapshot ? File(p.join(dir.path, _snapshotName)) : null;
        final files = File(filesListIn(root));
        if (await files.exists()) {
          await applier.applySnapshotFiles(
            await SnapshotFiles.readList(files.path),
            SnapshotFiles(root),
            Directory(p.join(dir.path, 'staging')),
            (rel) => safeTarget(root, rel),
            database: database,
          );
        } else if (database != null) {
          await applier.applyDatabase(database);
        }
        final settingsFile = File(p.join(dir.path, _settingsName));
        if (await settingsFile.exists()) {
          await applier.applySettings(SettingsSnapshot.decode(await settingsFile.readAsString()));
        }
      }
      await cancel(root);
      lastOutcome = RestoreOutcome(pending.kind, pending.created, null, withFiles: pending.withFiles);
      debugPrint('[Restore] applied ${pending.kind.name} restore');
    } catch (e) {
      debugPrint('[Restore] restore failed: $e');
      lastOutcome = RestoreOutcome(pending.kind, pending.created, '$e', withFiles: pending.withFiles);
      try {
        await File(p.join(dir.path, _marker)).delete();
      } catch (markerError) {
        debugPrint('[Restore] could not drop the restore marker: $markerError');
      }
    }
  }

  @visibleForTesting
  static String? safeTarget(String root, String relative) {
    final rel = relative.replaceAll('\\', '/');
    if (rel.isEmpty || rel.startsWith('/') || rel.contains(':')) return null;
    if (!includeInFullBackup(rel)) return null;
    final target = p.normalize(p.joinAll([root, ...p.posix.split(rel)]));
    return p.isWithin(root, target) ? target : null;
  }
}

class RestoreOutcome {
  const RestoreOutcome(this.kind, this.backupCreated, this.error, {this.withFiles = false});

  final PendingRestoreKind kind;
  final bool withFiles;
  final DateTime backupCreated;

  final String? error;
}
