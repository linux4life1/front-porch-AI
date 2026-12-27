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
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import 'package:front_porch_ai/app_version.dart';
import 'package:front_porch_ai/services/storage/storage.dart' show devDataRootOverride, resolveAppDataRoot;
import 'package:front_porch_ai/database/growth_tombstones.dart';
import 'package:front_porch_ai/database/character_voice_receipts.dart'
    show CharacterVoiceReceipts, CharacterVoiceSave, createCharacterVoiceActivations, createCharacterVoiceCreateIntents, createCharacterVoiceReceipts;
import 'package:front_porch_ai/database/character_image_revision_receipts.dart' show createCharacterImageRevisionReceipts;
import 'package:front_porch_ai/database/schema_repair_columns.dart';
import 'package:front_porch_ai/services/group_seed_migration.dart';
import 'package:front_porch_ai/database/session_gen_overrides_heal.dart';
import 'package:front_porch_ai/utils/character_id.dart';
import 'package:front_porch_ai/models/chat_place_slots.dart';

part 'database.g.dart';
part 'context_budget_db.dart';
part 'database.tables.core.dart';
part 'database.tables.features.dart';
part 'database.repair.dart';
part 'database.migrations.dart';
part 'database.migrations.early.dart';
part 'database.migrations.mid.dart';
part 'database.migrations.late.dart';
part 'database.migrations.data.dart';
part 'database.queries.library.dart';
part 'database.queries.chat.dart';
part 'database.queries.groups.dart';
part 'database.queries.worlds.dart';
part 'database.queries.memory.dart';
part 'database.queries.objectives_rekey.dart';
part 'database.queries.memory_rekey.dart';

const _uuid = Uuid();

@DriftDatabase(
  tables: [
    Characters,
    Sessions,
    Messages,
    Groups,
    Folders,
    Personas,
    Worlds,
    ChatWorlds, // v40 — Living Worlds: per-chat world attachments
    ChatBiomeSpans, // v40 — Living Worlds: biome changeover spans
    MessageEmbeddings,
    DataBankEntries,
    JournalMemories, // v35 — The Journal: per-chat, per-character memory cards
    GrowthRings, // v36 — Growth Rings: per-chat, per-character growth entries
    GrowthState, // v36 — Growth Rings: per-session pass cursor
    GrowthMoments, // v68 — Boons & Bogies: over-budget milestone moments
    Objectives,
    StoryProjects,
    SyncMeta,
    AvatarImages,
    GroupMembers, // group-owned characters (clean break from library; see class docs)
    WebAuthCredentials, // v33 — web secure-login account
    WebAuthSessions, // v33 — persisted web-login sessions
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase._internal(super.e);

  final StreamController<String> _deletedSessions = StreamController<String>.broadcast(sync: true);

  Stream<String> get deletedSessions => _deletedSessions.stream;

  void noteSessionsDeleted(Iterable<String> ids) {
    if (_deletedSessions.isClosed) return;
    ids.forEach(_deletedSessions.add);
  }

  @override
  Future<void> close() {
    unawaited(_deletedSessions.close());
    return super.close();
  }

  static AppDatabase? _instance;
  static String? _dbPath;
  static String? _dbDir;

  static AppDatabase? get current => _instance;

  static Future<AppDatabase> instance() async {
    if (_instance != null) return _instance!;
    final prefs = await SharedPreferences.getInstance();
    final rootPathKey = isPreRelease ? 'root_path_beta' : 'root_path';
    final rootPath = prefs.getString(rootPathKey);
    final defaultRootName = isPreRelease ? 'FrontPorchAI-Beta' : 'FrontPorchAI';
    final basePath = resolveAppDataRoot(
      override: devDataRootOverride(),
      prefRoot: rootPath,
      docsDir: (await getApplicationDocumentsDirectory()).path,
      defaultRootName: defaultRootName,
    );
    final dbDir = p.join(basePath, 'KoboldManager');
    _dbDir = dbDir;

    final dbName = isPreRelease ? 'front_porch_beta.db' : 'front_porch.db';
    final file = File(p.join(dbDir, dbName));
    await file.parent.create(recursive: true);

    if (isPreRelease && !file.existsSync()) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final shown = prefs.getBool('beta_stable_import_shown') ?? false;
        if (shown) {
          final skipped = prefs.getBool('beta_stable_import_skipped') ?? false;
          if (!skipped) {
            final prodFile = File(p.join(dbDir, 'front_porch.db'));
            if (prodFile.existsSync()) {
              debugPrint('[DB] Pre-release build — copying production DB to beta DB');
              await prodFile.copy(file.path);
            }
          }
        } else {
          debugPrint('[DB] Pre-release build — import dialog pending, skipping copy');
        }
      } catch (e) {
        debugPrint('[DB] Beta DB seed copy failed (non-fatal): $e');
      }
    }

    _dbPath = file.path;
    _instance = AppDatabase._internal(
      NativeDatabase.createInBackground(
        file,
        setup: (db) {
          db.execute('PRAGMA synchronous = FULL');
          debugPrint('[DB] PRAGMA synchronous = FULL set');
        },
      ),
    );

    await _instance!._repairMissingSchemaColumns();

    return _instance!;
  }

  static String? get dbFilePath => _dbPath;

  static String? get dbDirPath => _dbDir;

  static Future<void> closeAndReset() async {
    if (_instance != null) {
      await _instance!.close();
      _instance = null;
    }
  }

  Future<String> insertCharacterReturningId(CharactersCompanion character) async {
    final id = character.id.present ? character.id.value : _uuid.v4();
    character = character.copyWith(id: Value(id));
    await into(characters).insert(character);
    await bumpSyncVersion();
    return id;
  }

  factory AppDatabase.forTesting({bool sameIsolate = false, QueryExecutor? executor}) {
    if (executor != null) return AppDatabase._internal(executor);
    if (sameIsolate) {
      return AppDatabase._internal(NativeDatabase.memory());
    }
    final tmpDir = Directory.systemTemp.createTempSync('fpai_test_');
    final file = File('${tmpDir.path}/test.db');
    return AppDatabase._internal(NativeDatabase.createInBackground(file, setup: (db) => db.execute('PRAGMA synchronous = FULL')));
  }

  factory AppDatabase.forReunification(File file) {
    return AppDatabase._internal(NativeDatabase.createInBackground(file, setup: (db) => db.execute('PRAGMA synchronous = FULL')));
  }

  @override
  int get schemaVersion => 80;

  @override
  MigrationStrategy get migration =>
      MigrationStrategy(onCreate: (Migrator m) => _onCreateMigration(m), onUpgrade: (Migrator m, int from, int to) => _onUpgradeMigration(m, from, to));
}
