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

import 'package:flutter/widgets.dart';
import 'package:front_porch_ai/app_version.dart';
import 'package:front_porch_ai/database/data_migration_service.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/dialogs/dialogs.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart' show BackupListing;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class StartupRecovery {
  StartupRecovery(this._rebuild);

  final void Function(VoidCallback fn) _rebuild;

  bool _dbHealthy = true;

  bool isMigrating = false;
  bool isDbCorrupt = false;
  List<BackupListing> availableBackups = [];
  String migrationStep = '';
  int migrationCurrent = 0;
  int migrationTotal = 1;

  void continueWithoutRestoring(BuildContext context) {
    if (context.mounted) _rebuild(() => isDbCorrupt = false);
  }

  Future<void> checkDbHealth(BuildContext context) async {
    if (_dbHealthy) {
      try {
        final db = await AppDatabase.instance();
        _dbHealthy = await db.integrityCheck();
      } catch (_) {
        _dbHealthy = false;
      }
    }
    if (_dbHealthy) return;

    final backups = <BackupListing>[
      for (final file in await BackupService.listBackups()) (file: file, stat: await file.stat()),
    ];
    if (context.mounted) {
      _rebuild(() {
        isDbCorrupt = true;
        availableBackups = backups;
      });
    }
  }

  Future<void> restoreBackup(BuildContext context, File backup) async {
    if (context.mounted) {
      _rebuild(() {
        isDbCorrupt = false;
        isMigrating = true;
        migrationStep = 'Restoring backup...';
        migrationCurrent = 1;
        migrationTotal = 2;
      });
    }

    try {
      await BackupService.restoreBackup(backup.path);

      if (context.mounted) {
        _rebuild(() {
          migrationStep = 'Reopening database...';
          migrationCurrent = 2;
        });
      }

      final rebound = await _rebindAfterDatabaseSwap(context);

      if (context.mounted) {
        if (rebound) {
          _rebuild(() => isMigrating = false);
        } else {
          _rebuild(() {
            migrationStep =
                'Backup restored. Please close and reopen Front Porch AI '
                'to finish.';
          });
        }
      }

      debugPrint('[DB] Backup restored successfully from: ${backup.path}');
    } catch (e) {
      debugPrint('[DB] Backup restore failed: $e');
      if (context.mounted) {
        _rebuild(() {
          migrationStep =
              'Restore failed. Please close and reopen Front Porch AI, '
              'then try another backup.';
        });
      }
    }
  }

  Future<bool> _rebindAfterDatabaseSwap(BuildContext context, {bool cleanOrphanedImages = false}) async {
    if (!context.mounted) return false;

    final newDb = await reopenAndRebindDatabase(context, cleanOrphanedImages: cleanOrphanedImages);
    if (newDb == null) return false;

    try {
      _dbHealthy = await newDb.integrityCheck();
    } catch (e) {
      debugPrint('[DB] Integrity check after database swap failed: $e');
      return false;
    }
    return true;
  }

  Future<void> showStableDbImportIfNeeded(BuildContext context) async {
    if (!isPreRelease) return;

    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('beta_stable_import_shown') ?? false) return;

    final stablePath = await StableDbImportDialog.stableDbPath();
    if (stablePath == null) return;

    final betaDbPath = p.join(
      (await getApplicationDocumentsDirectory()).path,
      'FrontPorchAI-Beta',
      'KoboldManager',
      'front_porch_beta.db',
    );
    final db = AppDatabase.current;
    if (db == null || AppDatabase.dbFilePath != betaDbPath) return;
    if (!await db.hasNoUserContent()) return;
    if (!context.mounted) return;

    await StableDbImportDialog.show(context);

    if (prefs.getBool('beta_stable_import_skipped') ?? false) return;

    try {
      await AppDatabase.closeAndReset();
      await File(stablePath).copy(betaDbPath);
      for (final sidecar in ['$betaDbPath-wal', '$betaDbPath-shm']) {
        try {
          await File(sidecar).delete();
        } catch (_) { /* no-op */ }
      }
      debugPrint('[DB] Pre-release build — imported stable DB to beta DB');
    } catch (e) {
      debugPrint('[DB] Stable DB import failed (non-fatal): $e');
    }

    await _rebindAfterDatabaseSwap(context, cleanOrphanedImages: true);
  }

  Future<void> runMigrationIfNeeded(BuildContext context) async {
    final needsMigration = Provider.of<bool>(context, listen: false);
    if (!needsMigration) return;

    _rebuild(() => isMigrating = true);

    final db = liveDatabase(context);
    final migration = DataMigrationService(db);
    try {
      await migration.migrate(
        onProgress: (step, current, total) {
          if (context.mounted) {
            _rebuild(() {
              migrationStep = step;
              migrationCurrent = current;
              migrationTotal = total;
            });
          }
          debugPrint('DB Migration [$current/$total]: $step');
        },
      );
    } catch (e) {
      debugPrint('[DB Migration] Failed — continuing without it: $e');
    }

    if (context.mounted) {
      _rebuild(() => isMigrating = false);
    }
  }
}
