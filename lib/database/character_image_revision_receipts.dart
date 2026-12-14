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

  Future<bool> hasCommittedCharacterImageRevision(String revision) async {
    final row = await customSelect('SELECT 1 FROM character_image_revision_receipts WHERE revision = ?', variables: [Variable(revision)]).getSingleOrNull();
    return row != null;
  }
}
