// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:drift/drift.dart';

import 'database.dart';

const createCharacterVoiceReceipts = '''
CREATE TABLE IF NOT EXISTS character_voice_receipts (
  operation TEXT NOT NULL PRIMARY KEY,
  target_id TEXT NOT NULL,
  name TEXT NOT NULL,
  voice_id TEXT NOT NULL
)''';

typedef CharacterVoiceReceipt = ({String id, String name, String voice});

extension CharacterVoiceReceipts on AppDatabase {
  Future<CharacterVoiceReceipt?> characterVoiceReceipt(String operation) async {
    final row = await customSelect(
      'SELECT target_id, name, voice_id FROM character_voice_receipts WHERE operation = ?',
      variables: [Variable(operation)],
    ).getSingleOrNull();
    return row == null ? null : (id: row.read<String>('target_id'), name: row.read<String>('name'), voice: row.read<String>('voice_id'));
  }

  Future<bool> hasCommittedCharacterVoice(String voice) async {
    final row = await customSelect(
      'SELECT 1 AS found FROM character_voice_receipts WHERE voice_id = ? LIMIT 1',
      variables: [Variable(voice)],
    ).getSingleOrNull();
    return row != null;
  }
}

/// The authoring call follows several existing writers. Bind the receipt to
/// the same Drift transaction as the writer that actually stores the voice.
class CharacterVoiceSave {
  const CharacterVoiceSave(this.database, this.operation, this.voice, {this.expectedVoice});

  final AppDatabase database;
  final String operation;
  final String voice;
  final String? expectedVoice;
  static final _scope = Object();

  static CharacterVoiceSave? get current => Zone.current[_scope] as CharacterVoiceSave?;

  Future<T> run<T>(Future<T> Function() write) => runZoned(write, zoneValues: {_scope: this});

  void verifyPreviousVoice(String? previous) {
    if (expectedVoice != null && expectedVoice != (previous ?? '')) {
      throw StateError('The saved voice changed. Reopen the editor before saving.');
    }
  }

  Future<void> record(AppDatabase db, {required String id, required String name, required String? assignedVoice}) async {
    if (!identical(database, db) || assignedVoice != voice) throw StateError('The voice save target changed.');
    await db.customStatement('INSERT INTO character_voice_receipts (operation, target_id, name, voice_id) VALUES (?, ?, ?, ?)', [operation, id, name, voice]);
  }
}
