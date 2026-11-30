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

// Receipts for vanished Growth Rings. A ring row that is deleted leaves no
// trace of its own, and the six rows that went missing from a live library on
// 2026-11-28 could not be blamed on anything: the app keeps no log file, so
// every delete path was invisible after the fact. This is the durable answer —
// an `AFTER DELETE` trigger on growth_rings copies each dying row into
// growth_tombstones along with the caller the code just named, so the next
// disappearance arrives with a name attached, including deletes this repo's
// Dart never issued (an older build on the same file, an external raw-SQL
// writer). Deliberately raw DDL: no Drift table declaration, so no codegen and
// no second place to keep in step.

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

/// Caller stamped on a tombstone when no Dart path named itself.
const kGrowthDeleteUnattributed = 'unattributed';

/// Tombstones kept before the oldest are pruned (one chat's whole life is a
/// few dozen rows, so this is years of receipts and a few hundred KB).
const kGrowthTombstoneKeep = 500;

const _tombstoneUuid = Uuid();

/// Token for this process launch, copied into every tombstone this process
/// stamps. A tombstone whose `instance_id` is not the current one was written
/// by another copy of the app (or an earlier launch of this one).
final String _tombstoneInstanceId = _tombstoneUuid.v4();

/// One vanished ring, as the trigger recorded it.
class GrowthTombstone {
  const GrowthTombstone({
    required this.ringRowid,
    required this.ringId,
    required this.sessionId,
    required this.characterId,
    required this.category,
    required this.content,
    required this.strength,
    required this.pinned,
    required this.retired,
    required this.advanceCount,
    required this.bogeyPending,
    required this.bogeyDelivered,
    required this.sourceMessageIds,
    required this.metadata,
    required this.caller,
    required this.instanceId,
    required this.deletedAt,
  });

  final int? ringRowid;
  final String ringId;
  final String? sessionId;
  final String? characterId;
  final String? category;
  final String? content;
  final double? strength;
  final bool pinned;
  final bool retired;
  final int advanceCount;
  final String? bogeyPending;
  final bool bogeyDelivered;
  final String? sourceMessageIds;
  final String? metadata;

  /// Who asked for the delete (`timeline-sweep@pos=74`), or
  /// [kGrowthDeleteUnattributed] when nothing named itself.
  final String caller;

  /// The launch that stamped the caller; null when the caller is unattributed.
  final String? instanceId;
  final int deletedAt;

  DateTime get deletedAtTime => DateTime.fromMillisecondsSinceEpoch(deletedAt);

  Map<String, dynamic> toMap() => {
    'ringRowid': ringRowid,
    'ringId': ringId,
    'sessionId': sessionId,
    'characterId': characterId,
    'category': category,
    'content': content,
    'strength': strength,
    'pinned': pinned,
    'retired': retired,
    'advanceCount': advanceCount,
    'bogeyPending': bogeyPending,
    'bogeyDelivered': bogeyDelivered,
    'sourceMessageIds': sourceMessageIds,
    'metadata': metadata,
    'caller': caller,
    'instanceId': instanceId,
    'deletedAt': deletedAt,
  };
}

/// Serializes caller stamping in this process: two overlapping deletes cannot
/// cross-blame each other for the caller in the shared context row.
Future<void> _stampLock = Future<void>.value();

Future<T> _serializedOnStampLock<T>(Future<T> Function() body) {
  final run = _stampLock.then((_) => body());
  // The next waiter runs whatever this one did, error included.
  _stampLock = run.then((_) {}, onError: (_) {});
  return run;
}

/// The `AFTER DELETE` trigger body, kept apart so [GrowthTombstones
/// .ensureGrowthTombstoneSchema] can leave it out of the batch when
/// `growth_rings` is still in its pre-v68 shape.
const _growthTombstoneTriggerDdl =
    '''
  CREATE TRIGGER IF NOT EXISTS growth_rings_tombstone
  AFTER DELETE ON growth_rings
  BEGIN
    INSERT INTO growth_tombstones (
      ring_rowid, ring_id, session_id, character_id, category, content,
      strength, pinned, retired, advance_count, bogey_pending,
      bogey_delivered, source_message_ids, metadata, caller,
      instance_id, deleted_at)
    VALUES (
      OLD.rowid, OLD.id, OLD.session_id, OLD.character_id,
      OLD.category, OLD.content, OLD.strength, OLD.pinned, OLD.retired,
      OLD.advance_count, OLD.bogey_pending, OLD.bogey_delivered,
      OLD.source_message_ids, OLD.metadata,
      COALESCE(
        (SELECT caller FROM growth_delete_context WHERE id = 1),
        '$kGrowthDeleteUnattributed'),
      (SELECT instance_id FROM growth_delete_context WHERE id = 1),
      CAST(strftime('%s', 'now') AS INTEGER) * 1000);
  END
''';

/// The receipt table, its context row, and the trigger that fills them.
extension GrowthTombstones on DatabaseConnectionUser {
  /// Create the tombstone table, the caller-context row and the trigger.
  /// Idempotent, and safe on every open: an upgrade can re-enter a step that
  /// already ran, and an older binary can stamp `user_version` back down.
  ///
  /// One batched statement on purpose: this runs in the create path of every
  /// fresh library and again on every launch through the repair pass, and the
  /// round trips there sit in front of the first query the app answers.
  /// [ringsAreCurrentShape] skips the shape probe for a caller that created
  /// `growth_rings` itself in the same migration.
  /// One statement each on purpose: Drift's `customStatement` prepares, so a
  /// multi-statement string is a syntax error. [ringsAreCurrentShape] skips the
  /// `pragma_table_info` probe, whose stream is the slow part of this on a
  /// create path that just made `growth_rings` itself.
  Future<void> ensureGrowthTombstoneSchema({
    bool ringsAreCurrentShape = false,
  }) async {
    final mayStamp =
        ringsAreCurrentShape ||
        (await _growthRingColumns()).contains('advance_count');
    if (!mayStamp) {
      debugPrint(
        '[Growth] tombstone trigger deferred: growth_rings has no '
        'advance_count yet; retried on the next open',
      );
    }
    await customStatement('''
      CREATE TABLE IF NOT EXISTS growth_tombstones (
        ring_rowid INTEGER,
        ring_id TEXT NOT NULL,
        session_id TEXT,
        character_id TEXT,
        category TEXT,
        content TEXT,
        strength REAL,
        pinned INTEGER,
        retired INTEGER,
        advance_count INTEGER,
        bogey_pending TEXT,
        bogey_delivered INTEGER,
        source_message_ids TEXT,
        metadata TEXT,
        caller TEXT NOT NULL DEFAULT '$kGrowthDeleteUnattributed',
        instance_id TEXT,
        deleted_at INTEGER NOT NULL
      )
    ''');
    await customStatement('''
      CREATE INDEX IF NOT EXISTS growth_tombstones_session_time
      ON growth_tombstones (session_id, deleted_at)
    ''');
    await customStatement('''
      CREATE TABLE IF NOT EXISTS growth_delete_context (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        caller TEXT NOT NULL DEFAULT '$kGrowthDeleteUnattributed',
        instance_id TEXT,
        stamped_at INTEGER
      )
    ''');
    await customStatement(
      'INSERT OR IGNORE INTO growth_delete_context (id) VALUES (1)',
    );
    if (mayStamp) {
      try {
        await customStatement(_growthTombstoneTriggerDdl);
      } catch (e) {
        debugPrint('[Growth] ⚠ tombstone trigger not installed: $e');
      }
    }
    try {
      await customStatement('''
        DELETE FROM growth_tombstones WHERE rowid NOT IN (
          SELECT rowid FROM growth_tombstones
          ORDER BY deleted_at DESC, rowid DESC LIMIT $kGrowthTombstoneKeep
        )
      ''');
    } catch (e) {
      debugPrint('[Growth] ⚠ tombstone prune skipped: $e');
    }
  }

  /// Run [body] with [caller] named as the deleter of `growth_rings` rows, so
  /// every tombstone the body writes carries it, then clear it again. The
  /// clear matters: a stale name left behind would blame the last honest path
  /// for the next quiet delete.
  Future<T> withGrowthDeleteCaller<T>(
    String caller,
    Future<T> Function() body,
  ) => _serializedOnStampLock(() async {
    await _writeGrowthDeleteCaller(caller);
    try {
      return await body();
    } finally {
      try {
        await _writeGrowthDeleteCaller(kGrowthDeleteUnattributed);
      } catch (e) {
        debugPrint('[Growth] ⚠ tombstone caller not cleared: $e');
      }
    }
  });

  /// The most recent [limit] receipts, newest first, optionally narrowed to one
  /// chat or one ring id.
  Future<List<GrowthTombstone>> growthTombstonesFor({
    String? sessionId,
    String? ringId,
    int limit = 50,
  }) async {
    try {
      final where = <String>[];
      final vars = <Variable<Object>>[];
      if (sessionId != null) {
        where.add('session_id = ?');
        vars.add(Variable(sessionId));
      }
      if (ringId != null) {
        where.add('ring_id = ?');
        vars.add(Variable(ringId));
      }
      final rows = await customSelect(
        'SELECT * FROM growth_tombstones'
        '${where.isEmpty ? '' : ' WHERE ${where.join(' AND ')}'}'
        ' ORDER BY deleted_at DESC, rowid DESC LIMIT ?',
        variables: [...vars, Variable(limit)],
      ).get();
      return [for (final r in rows) _tombstoneOf(r.data)];
    } catch (e) {
      debugPrint('[Growth] ⚠ tombstones unreadable: $e');
      return const [];
    }
  }

  /// `customStatement` binds raw values (unlike `customSelect`/`customUpdate`,
  /// which take [Variable]s), so the list here stays plain Dart.
  Future<void> _writeGrowthDeleteCaller(String caller) => customStatement(
    'UPDATE growth_delete_context SET caller = ?, instance_id = ?, '
    'stamped_at = ? WHERE id = 1',
    [
      caller,
      caller == kGrowthDeleteUnattributed ? null : _tombstoneInstanceId,
      DateTime.now().millisecondsSinceEpoch,
    ],
  );

  Future<Set<String>> _growthRingColumns() async {
    try {
      final rows = await customSelect(
        "SELECT name FROM pragma_table_info('growth_rings')",
      ).get();
      return {for (final r in rows) r.data['name'] as String};
    } catch (e) {
      debugPrint('[Growth] ⚠ growth_rings not readable for tombstones: $e');
      return const {};
    }
  }

  GrowthTombstone _tombstoneOf(Map<String, Object?> d) => GrowthTombstone(
    ringRowid: d['ring_rowid'] as int?,
    ringId: d['ring_id'] as String? ?? '',
    sessionId: d['session_id'] as String?,
    characterId: d['character_id'] as String?,
    category: d['category'] as String?,
    content: d['content'] as String?,
    strength: (d['strength'] as num?)?.toDouble(),
    pinned: (d['pinned'] as int? ?? 0) != 0,
    retired: (d['retired'] as int? ?? 0) != 0,
    advanceCount: d['advance_count'] as int? ?? 0,
    bogeyPending: d['bogey_pending'] as String?,
    bogeyDelivered: (d['bogey_delivered'] as int? ?? 0) != 0,
    sourceMessageIds: d['source_message_ids'] as String?,
    metadata: d['metadata'] as String?,
    caller: d['caller'] as String? ?? kGrowthDeleteUnattributed,
    instanceId: d['instance_id'] as String?,
    deletedAt: d['deleted_at'] as int? ?? 0,
  );
}
