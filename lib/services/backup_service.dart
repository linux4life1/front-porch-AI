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
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/app_version.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/backup/backup_db_scrub.dart';
import 'package:front_porch_ai/services/backup/backup_manifest.dart';
import 'package:front_porch_ai/services/backup/backup_retention.dart';
import 'package:front_porch_ai/services/backup/full_backup_writer.dart';
import 'package:front_porch_ai/services/backup/pending_restore.dart';
import 'package:front_porch_ai/services/backup/settings_snapshot.dart';
import 'package:front_porch_ai/services/backup/snapshot_files.dart';
import 'package:front_porch_ai/services/prefs_recovery.dart';

class BackupService {
  static const int maxBackups = BackupRetention.maxBackups;
  static const int dailyRetentionDays = BackupRetention.dailyRetentionDays;

  static const Duration _autoBackupInterval = Duration(minutes: 30);
  static const String _backupDir = 'backups';
  static Timer? _autoBackupTimer;

  static void startAutoBackup() {
    if (_autoBackupTimer != null) return;
    debugPrint('[Backup] Auto-backup started (every ${_autoBackupInterval.inMinutes} minutes)');
    _autoBackupTimer = Timer.periodic(_autoBackupInterval, (_) async {
      try {
        final created = await createBackup();
        if (created != null) await pruneBackups();
        await PrefsRecovery.snapshotGood();
      } catch (e) {
        debugPrint('[Backup] Auto-backup failed: $e');
      }
    });
  }

  static Future<Directory> _getBackupDir() async {
    final dbPath = AppDatabase.dbFilePath;
    if (dbPath == null) throw StateError('Database path not initialized');
    final parentDir = path.dirname(dbPath); // .../KoboldManager/
    final backupDir = Directory(path.join(parentDir, _backupDir));
    if (!await backupDir.exists()) {
      await backupDir.create(recursive: true);
    }
    return backupDir;
  }

  static Future<String?> createBackup() async {
    final dbPath = AppDatabase.dbFilePath;
    if (dbPath == null) return null;

    final dbFile = File(dbPath);
    if (!await dbFile.exists()) return null;

    final backupDir = await _getBackupDir();
    final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-').replaceAll('.', '-');
    final backupPath = path.join(backupDir.path, 'front_porch_$timestamp.db');

    if (!await snapshotDatabaseTo(backupPath)) return null;
    await _writeSettingsSidecar(backupPath);
    await _keepUserFiles(backupPath);
    debugPrint('[Backup] Created backup: $backupPath');
    return backupPath;
  }

  static Future<bool> snapshotDatabaseTo(String target) async {
    try {
      final db = await AppDatabase.instance();
      await db.customStatement("VACUUM INTO '${target.replaceAll("'", "''")}'");
      return true;
    } catch (e) {
      debugPrint('[Backup] VACUUM INTO failed, no backup written: $e');
      try {
        final partial = File(target);
        if (await partial.exists()) await partial.delete();
      } catch (e) {
        debugPrint('[Backup] Could not remove partial backup: $e');
      }
      return false;
    }
  }

  static String settingsPathFor(String dbBackupPath) => '${path.withoutExtension(dbBackupPath)}.settings.json';

  static String? get storageRoot {
    final dbPath = AppDatabase.dbFilePath;
    if (dbPath == null) return null;
    return path.dirname(path.dirname(dbPath));
  }

  static Future<void> _writeSettingsSidecar(String backupPath) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final snapshot = SettingsSnapshot.capture(
        prefs,
        isNightly: isPreRelease,
        includeSecrets: false,
        root: storageRoot,
      );
      final target = settingsPathFor(backupPath);
      final tmp = File('$target.tmp');
      await tmp.writeAsString(snapshot.encode(), flush: true);
      await tmp.rename(target);
    } catch (e) {
      debugPrint('[Backup] settings were not saved with the snapshot: $e');
    }
  }

  static Future<void> _fileStoreTurn = Future.value();

  static Future<void> _inFileStoreTurn(Future<void> Function() work) {
    final next = _fileStoreTurn.then((_) => work());
    _fileStoreTurn = next.catchError((Object e) {
      debugPrint('[Backup] file store work failed: $e');
    });
    return _fileStoreTurn;
  }

  static Future<void> _keepUserFiles(String backupPath) async {
    final root = storageRoot;
    if (root == null) return;
    await _inFileStoreTurn(() => SnapshotFiles(root).capture(backupPath));
  }

  static Future<void> _cleanUpFileStore() async {
    final root = storageRoot;
    if (root == null) return;
    await _inFileStoreTurn(() => SnapshotFiles(root).cleanUp(alsoKeep: [PendingRestore.filesListIn(root)]));
  }

  static Future<void> deleteBackup(File backup, {bool cleanUp = true}) async {
    await backup.delete();
    for (final side in [settingsPathFor(backup.path), SnapshotFiles.listPathFor(backup.path)]) {
      if (await File(side).exists()) await File(side).delete();
    }
    final replaced = Directory('${path.withoutExtension(backup.path)}.files');
    if (await replaced.exists()) await replaced.delete(recursive: true);
    if (cleanUp) await _cleanUpFileStore();
  }

  static Future<List<BackupEntry>> listEntries() async {
    final out = <BackupEntry>[];
    for (final f in await listBackups()) {
      try {
        final stat = f.statSync();
        out.add(
          BackupEntry(
            f,
            stat.size,
            stat.modified.toLocal(),
            File(settingsPathFor(f.path)).existsSync(),
            hasFiles: File(SnapshotFiles.listPathFor(f.path)).existsSync(),
          ),
        );
      } catch (e) {
        debugPrint('[Backup] could not read ${f.path}: $e');
      }
    }
    return out;
  }

  static Future<void> stageSnapshotSettings(BackupEntry entry) async {
    final root = storageRoot;
    if (root == null) throw StateError('Database path not initialized');
    await PendingRestore.stageSettings(
      root,
      entry.hasSettings ? File(settingsPathFor(entry.file.path)) : null,
      entry.modified,
      files: _filesOf(entry),
    );
  }

  static File? _filesOf(BackupEntry entry) => entry.hasFiles ? File(SnapshotFiles.listPathFor(entry.file.path)) : null;

  static Future<void> stageSnapshotRestore(BackupEntry entry, {required bool withSettings}) async {
    final root = storageRoot;
    if (root == null) throw StateError('Database path not initialized');
    await PendingRestore.stageSnapshot(
      root,
      entry.file,
      withSettings && entry.hasSettings ? File(settingsPathFor(entry.file.path)) : null,
      entry.modified,
      files: withSettings ? _filesOf(entry) : null,
    );
  }

  static Future<String> createFullBackup(
    String folder, {
    required bool includeSecrets,
    void Function(int done, int total)? onFile,
  }) async {
    final root = storageRoot;
    final db = AppDatabase.current ?? await AppDatabase.instance();
    if (root == null) throw StateError('Database path not initialized');
    final stamp = DateTime.now().toIso8601String().substring(0, 19).replaceAll(':', '-').replaceAll('T', '_');
    final channel = isPreRelease ? 'Rawhide-' : '';
    final out = File(path.join(folder, 'FrontPorchAI-${channel}backup-$stamp${BackupManifest.fileExtension}'));
    final writer = FullBackupWriter(
      root: root,
      prefs: await SharedPreferences.getInstance(),
      nightly: isPreRelease,
      appVersion: appVersion,
      schemaVersion: db.schemaVersion,
      snapshotDatabase: snapshotDatabaseTo,
    );
    await writer.write(out, includeSecrets: includeSecrets, onFile: onFile);
    return out.path;
  }

  static Future<BackupManifest> stageFullRestore(File archive, {bool move = false}) async {
    final root = storageRoot;
    final db = AppDatabase.current ?? await AppDatabase.instance();
    if (root == null) throw StateError('Database path not initialized');
    final manifest = await PendingRestore.inspect(archive);
    final refusal = manifest.refusal(currentSchema: db.schemaVersion);
    if (refusal != null) throw FormatException(refusal);
    return PendingRestore.stageFull(root, archive, currentSchema: db.schemaVersion, move: move);
  }

  static Future<PendingRestore?> pendingRestore() async {
    final root = storageRoot;
    return root == null ? null : PendingRestore.read(root);
  }

  static Future<void> cancelPendingRestore() async {
    final root = storageRoot;
    if (root != null) await PendingRestore.cancel(root);
  }

  static Future<List<File>> listBackups() async {
    try {
      final backupDir = await _getBackupDir();
      final files = <File>[];
      await for (final entity in backupDir.list()) {
        if (entity is File && entity.path.endsWith('.db')) {
          files.add(entity);
        }
      }
      files.sort((a, b) {
        final aStat = a.statSync();
        final bStat = b.statSync();
        return bStat.modified.compareTo(aStat.modified);
      });
      return files;
    } catch (e) {
      debugPrint('[Backup] Could not list backups: $e');
      return [];
    }
  }

  static Future<void> restoreBackup(String backupPath) async {
    final dbPath = AppDatabase.dbFilePath;
    if (dbPath == null) throw StateError('Database path not initialized');

    final backupFile = File(backupPath);
    if (!await backupFile.exists()) {
      throw FileSystemException('Backup file not found', backupPath);
    }

    final staged = File('$dbPath.restore.tmp');
    await BackupDbScrub.stageCopy(backupPath, staged.path, dbPath);

    await AppDatabase.closeAndReset();

    await staged.rename(dbPath);
    for (final suffix in const ['-wal', '-shm']) {
      try {
        await File('$dbPath$suffix').delete();
      } on PathNotFoundException { /* no-op */ } catch (e) {
        debugPrint('[Backup] Could not remove stale $suffix file: $e');
      }
    }

    debugPrint('[Backup] Restored backup from: $backupPath');
  }

  static Future<void> pruneBackups() async {
    final backups = await listBackups(); // newest first (by mtime)
    final entries = [for (final f in backups) (path: f.path, modified: f.statSync().modified)];
    final drop = BackupRetention.toDrop(entries, DateTime.now());

    for (final f in backups) {
      if (!drop.contains(f.path)) continue;
      try {
        await deleteBackup(f, cleanUp: false);
        debugPrint('[Backup] Pruned old backup: ${f.path}');
      } catch (e) {
        debugPrint('[Backup] Failed to prune: $e');
      }
    }
    await _cleanUpFileStore();
  }

  @visibleForTesting
  static Set<String> backupsToDrop(List<({String path, DateTime modified})> backupsNewestFirst, DateTime now) =>
      BackupRetention.toDrop(backupsNewestFirst, now);

  @visibleForTesting
  static Set<String> backupsToKeep(List<({String path, DateTime modified})> backupsNewestFirst, DateTime now) =>
      BackupRetention.toKeep(backupsNewestFirst, now);
}

class BackupEntry {
  const BackupEntry(this.file, this.size, this.modified, this.hasSettings, {this.hasFiles = false});

  final File file;
  final int size;
  final DateTime modified;

  final bool hasSettings;

  final bool hasFiles;
}
