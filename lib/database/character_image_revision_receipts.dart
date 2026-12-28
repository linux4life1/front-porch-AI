// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:drift/drift.dart';

import 'database.dart';

const createCharacterImageRevisionReceipts = '''
CREATE TABLE IF NOT EXISTS character_image_revision_receipts (
  revision TEXT NOT NULL PRIMARY KEY
)''';

extension CharacterImageRevisionReceipts on AppDatabase {
  Future<void> recordCharacterImageRevision(String revision) =>
      customStatement('INSERT INTO character_image_revision_receipts (revision) VALUES (?)', [revision]);

  Future<Set<String>> liveCharacterImages() async {
    final rows = await customSelect('''
      SELECT image_path AS path FROM characters WHERE deleted_at IS NULL AND image_path IS NOT NULL
      UNION SELECT avatar_filename FROM group_members WHERE avatar_filename IS NOT NULL
    ''').get();
    return rows.map((row) => row.read<String>('path').replaceAll('\\', '/')).toSet();
  }

  Future<List<String>> newestCharacterImageRevisions() =>
      customSelect('SELECT revision FROM character_image_revision_receipts ORDER BY rowid DESC').map((row) => row.read<String>('revision')).get();

  Future<void> forgetCharacterImageRevision(String revision) => customStatement('DELETE FROM character_image_revision_receipts WHERE revision = ?', [revision]);

  Future<bool> hasCommittedCharacterImageRevision(String revision) async {
    final row = await customSelect('SELECT 1 FROM character_image_revision_receipts WHERE revision = ?', variables: [Variable(revision)]).getSingleOrNull();
    return row != null;
  }
}
