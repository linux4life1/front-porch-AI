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

import 'dart:ffi';
import 'dart:io';

import 'package:front_porch_ai/services/tts/voice_creation/voice_creation.dart';

import 'package:flutter/material.dart';
import 'package:front_porch_ai/app_version.dart';
import 'package:front_porch_ai/database/data_migration_service.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/atomic_prefs_store.dart';
import 'package:front_porch_ai/services/backup/pending_restore.dart';
import 'package:front_porch_ai/services/file_consolidation_service.dart';
import 'package:front_porch_ai/services/prefs_recovery.dart';
import 'package:front_porch_ai/ui/widgets/db_init_error_app.dart';
import 'package:front_porch_ai/utils/native_exit.dart';
import 'package:front_porch_ai/utils/utils.dart' show StartupTrace;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/legacy.dart';

void ignoreSigpipe() {
  if (Platform.isWindows) return;
  try {
    final signal = DynamicLibrary.process().lookupFunction<Pointer<Void> Function(Int32, Pointer<Void>), Pointer<Void> Function(int, Pointer<Void>)>('signal');
    signal(13, Pointer<Void>.fromAddress(1));
  } catch (e) {
    debugPrint('Could not set SIG_IGN for SIGPIPE: $e');
  }
}

void installSignalHandlers() {
  if (!Platform.isWindows) {
    ProcessSignal.sigint.watch().listen((_) async {
      await VoiceCreation.stopAll();
      debugPrint('Caught SIGINT — exiting immediately.');
      Platform.isMacOS ? exitWithoutNativeFinalizers(0) : exit(0);
    });
    ProcessSignal.sigterm.watch().listen((_) async {
      await VoiceCreation.stopAll();
      debugPrint('Caught SIGTERM — exiting immediately.');
      Platform.isMacOS ? exitWithoutNativeFinalizers(0) : exit(0);
    });
  }
  ignoreSigpipe();
}

Future<void> healPrefsAndConsolidateFiles() async {
  AtomicPrefsStore.install();
  await PrefsRecovery.restoreBlankStore();
  await PrefsRecovery.moveLegacyWindowsFolder(nightly: isPreRelease);
  await PrefsRecovery.healIfCorrupt();
  StartupTrace.mark('PrefsRecovery.healIfCorrupt');

  try {
    final prefs = await SharedPreferences.getInstance();
    final layout = await PendingRestore.startupLayout(prefs, nightly: isPreRelease);
    await PendingRestore.applyAtStartup(root: layout.root, dbFile: layout.dbFile, prefs: prefs, nightly: isPreRelease);
  } catch (e) {
    debugPrint('[Restore] pending restore check failed: $e');
  }
  StartupTrace.mark('PendingRestore.applyAtStartup');

  try {
    await FileConsolidationService.consolidate();
  } catch (e) {
    debugPrint('Fatal error during file consolidation: $e');
  }
  StartupTrace.mark('FileConsolidationService.consolidate');
}

Future<({AppDatabase db, bool needsMigration})?> openDatabaseGuarded() async {
  final AppDatabase db;
  final bool needsMigration;
  try {
    db = await AppDatabase.instance();
    StartupTrace.mark('AppDatabase.instance (incl. schema migration)');
    needsMigration = !await DataMigrationService.isMigrated();
    StartupTrace.mark('DataMigrationService.isMigrated');
    await db.customSelect('SELECT 1').get();
    StartupTrace.mark('first DB query (SELECT 1)');
  } catch (e, st) {
    debugPrint('[DB] FATAL: could not open the database: $e\n$st');
    runApp(DbInitErrorApp(details: e.toString(), settingsFileCorrupt: e is FormatException));
    if (Platform.isWindows || Platform.isMacOS) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await windowManager.show();
        await windowManager.focus();
      });
    }
    return null;
  }
  return (db: db, needsMigration: needsMigration);
}
