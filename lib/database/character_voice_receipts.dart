// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:drift/drift.dart';

import 'database.dart';

/// The operation committed, but the caller is submitting different form data.
class ChangedVoiceSave extends StateError {
  ChangedVoiceSave(this.voice) : super('This recovered voice was already used to create a different card. Choose a new voice for this card.');
  final String voice;
}

const createCharacterVoiceReceipts = '''
CREATE TABLE IF NOT EXISTS character_voice_receipts (
  operation TEXT NOT NULL PRIMARY KEY,
  target_id TEXT NOT NULL,
  name TEXT NOT NULL,
  voice_id TEXT NOT NULL
)''';

const createCharacterVoiceActivations = '''
CREATE TABLE IF NOT EXISTS character_voice_activations (
  target TEXT NOT NULL PRIMARY KEY,
  operation TEXT NOT NULL UNIQUE,
  expires_at INTEGER NOT NULL
)''';

const createCharacterVoiceCreateIntents = '''
CREATE TABLE IF NOT EXISTS character_voice_create_intents (
  operation TEXT NOT NULL PRIMARY KEY,
  fingerprint TEXT NOT NULL
)''';

typedef CharacterVoiceReceipt = ({String id, String name, String voice});

class CharacterVoiceActivationConflict extends StateError {
  CharacterVoiceActivationConflict() : super('A voice Save is awaiting activation. Retry or discard that Save before editing this card.');
}

extension CharacterVoiceReceipts on AppDatabase {
  Future<void> reserveCharacterVoiceActivation(String target, String operation, DateTime expiry) => transaction(() async {
    await checkCharacterVoiceActivation(target, operation, lockWriter: true);
    await customStatement(
      'INSERT INTO character_voice_activations (target, operation, expires_at) VALUES (?, ?, ?) '
      'ON CONFLICT(target) DO UPDATE SET expires_at = excluded.expires_at',
      [target, operation, expiry.millisecondsSinceEpoch],
    );
  });

  Future<void> checkCharacterVoiceActivation(String target, String? operation, {bool lockWriter = false}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (lockWriter) {
      // Take the transaction's write lease before checking and changing the
      // card, so a second app cannot reserve activation between those steps.
      await customStatement('DELETE FROM character_voice_activations WHERE target = ? AND expires_at <= ?', [target, now]);
    }
    final pending = await pendingCharacterVoiceOperation(target, now: now);
    if (pending != null && pending != operation) throw CharacterVoiceActivationConflict();
  }

  Future<String?> pendingCharacterVoiceOperation(String target, {int? now}) async {
    final row = await customSelect(
      'SELECT operation FROM character_voice_activations WHERE target = ? AND expires_at > ?',
      variables: [Variable(target), Variable(now ?? DateTime.now().millisecondsSinceEpoch)],
    ).getSingleOrNull();
    return row?.read<String>('operation');
  }

  Future<void> checkGroupVoiceActivations(String groupId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    const targets = "SELECT 'member:' || id FROM group_members WHERE group_id = ?";
    await customStatement('DELETE FROM character_voice_activations WHERE target IN ($targets) AND expires_at <= ?', [groupId, now]);
    final pending = await customSelect(
      'SELECT 1 FROM character_voice_activations WHERE target IN ($targets) LIMIT 1',
      variables: [Variable(groupId)],
    ).getSingleOrNull();
    if (pending != null) throw CharacterVoiceActivationConflict();
  }

  Future<void> releaseCharacterVoiceActivation(String operation) => customStatement('DELETE FROM character_voice_activations WHERE operation = ?', [operation]);

  Future<CharacterVoiceReceipt?> characterVoiceReceipt(String operation, {String? createFingerprint}) async {
    final row = await customSelect(
      'SELECT receipt.target_id, receipt.name, receipt.voice_id, intent.fingerprint '
      'FROM character_voice_receipts receipt LEFT JOIN character_voice_create_intents intent USING (operation) WHERE receipt.operation = ?',
      variables: [Variable(operation)],
    ).getSingleOrNull();
    final recordedFingerprint = row?.readNullable<String>('fingerprint');
    if (createFingerprint != null && recordedFingerprint != null && recordedFingerprint != createFingerprint) {
      throw ChangedVoiceSave(row!.read<String>('voice_id'));
    }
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
  const CharacterVoiceSave(
    this.database,
    this.operation,
    this.voice, {
    this.expectedVoice,
    this.activationTarget,
    this.reusingCatalogVoice = false,
    this.createFingerprint,
  });

  final AppDatabase database;
  final String operation;
  final String voice;
  final String? expectedVoice;
  final String? activationTarget;
  final bool reusingCatalogVoice;
  final String? createFingerprint;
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
    if (activationTarget case final target?) {
      if (reusingCatalogVoice) {
        // There is no pending file publication for an existing voice. Keep
        // admission and receipt in the same writer transaction.
        await db.checkCharacterVoiceActivation(target, operation, lockWriter: true);
      } else if (await db.pendingCharacterVoiceOperation(target) != operation) {
        throw StateError('The voice Save was cleared or expired. Reopen the editor before saving.');
      }
    }
    await db.customStatement('INSERT INTO character_voice_receipts (operation, target_id, name, voice_id) VALUES (?, ?, ?, ?)', [operation, id, name, voice]);
    if (createFingerprint case final fingerprint?) {
      await db.customStatement('INSERT INTO character_voice_create_intents (operation, fingerprint) VALUES (?, ?)', [operation, fingerprint]);
    }
    await db.releaseCharacterVoiceActivation(operation);
  }
}
