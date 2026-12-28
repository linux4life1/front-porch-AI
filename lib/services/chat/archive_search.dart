// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/chat/archive_search_matcher.dart';

/// A saved conversation's owner, not an inferred match on a display name.
/// Group copies and scene guests have independent identities.
class ArchiveSearchOwner {
  const ArchiveSearchOwner(this.id, this.name, this.kind);
  final String id;
  final String name;
  final String kind;

  String get key => '$kind:$id';

  Map<String, Object> toJson() => {'id': id, 'name': name, 'kind': kind};
}

class ArchiveSearchHit {
  const ArchiveSearchHit({
    required this.messageId,
    required this.position,
    required this.sessionId,
    required this.sessionName,
    required this.sessionDate,
    required this.owner,
    required this.sender,
    required this.snippet,
  });

  final String messageId;
  final int position;
  final String sessionId;
  final String sessionName;
  final String sessionDate;
  final ArchiveSearchOwner owner;
  final String sender;
  final String snippet;

  Map<String, Object> toJson() => {
    'messageId': messageId,
    'position': position,
    'sessionId': sessionId,
    'sessionName': sessionName,
    'sessionDate': sessionDate,
    'owner': owner.toJson(),
    'sender': sender,
    'snippet': snippet,
  };
}

class ArchiveSearchPage {
  const ArchiveSearchPage(this.hits, this.nextCursor, {this.scanned = 0});
  final List<ArchiveSearchHit> hits;

  /// A keyset, not an offset into the result list. Null means the scan ended.
  final int? nextCursor;
  final int scanned;

  Map<String, Object?> toJson() => {'hits': hits.map((h) => h.toJson()).toList(), 'nextCursor': nextCursor, 'scanned': scanned};
}

const int archiveQueryLimit = 200;
const int archivePageSize = 40;
const int _scanPageSize = 128;
const int _scanBudget = 4096;

/// Split only the saved excerpt (not its date/speaker label) into safely
/// highlighted literal matches. The excerpt normalizes whitespace, so the
/// presentation needle follows the same display normalization.
List<({String text, bool matched})> archiveSnippetParts(String snippet, String query) {
  final normalized = query.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (normalized.isEmpty) return [(text: snippet, matched: false)];
  final needle = RegExp(RegExp.escape(normalized), caseSensitive: false, unicode: true);
  final parts = <({String text, bool matched})>[];
  var start = 0;
  for (final match in needle.allMatches(snippet)) {
    if (match.start > start) parts.add((text: snippet.substring(start, match.start), matched: false));
    parts.add((text: snippet.substring(match.start, match.end), matched: true));
    start = match.end;
  }
  if (start < snippet.length) parts.add((text: snippet.substring(start), matched: false));
  return parts;
}

/// Read-only local archive search. It scans the selected saved swipe and uses
/// the same reasoning exclusion as the transcript, never an LLM, index
/// service, stale copied text, or the live chat's mutable state. Keyset pages
/// bound memory even in an archive with very large individual conversations.
class ArchiveSearch {
  ArchiveSearch(this.db, {int? workerCount}) : _workerCount = (workerCount ?? (Platform.numberOfProcessors >= 4 ? 2 : 0)).clamp(0, 2);
  final AppDatabase db;
  final int _workerCount;

  Future<List<ArchiveSearchOwner>> owners() async {
    final rows = await db
        .customSelect(
          "SELECT c.id, c.name, 'character' AS kind FROM characters c "
          'WHERE c.deleted_at IS NULL AND EXISTS (SELECT 1 FROM sessions s '
          'WHERE s.character_id = c.id AND s.group_id IS NULL AND s.deleted_at IS NULL) '
          "UNION ALL SELECT g.id, g.name, 'group' AS kind FROM groups g "
          'WHERE g.deleted_at IS NULL AND EXISTS (SELECT 1 FROM sessions s '
          'WHERE s.group_id = g.id AND s.deleted_at IS NULL) '
          'ORDER BY name COLLATE NOCASE, kind, id',
        )
        .get();
    return [for (final row in rows) ArchiveSearchOwner(row.read<String>('id'), row.read<String>('name'), row.read<String>('kind'))];
  }

  Future<ArchiveSearchPage> search(String rawQuery, {String? ownerKind, String? ownerId, int? before, int limit = archivePageSize}) async {
    final query = rawQuery.trim();
    if (query.isEmpty || query.length > archiveQueryLimit) {
      throw ArgumentError('Search text must contain 1 to $archiveQueryLimit characters.');
    }
    if ((ownerKind == null) != (ownerId == null) ||
        (ownerKind != null && ownerKind != 'character' && ownerKind != 'group') ||
        (ownerId != null && ownerId.isEmpty) ||
        (before != null && before <= 0) ||
        limit < 1 ||
        limit > archivePageSize) {
      throw ArgumentError('Invalid conversation filter or search cursor.');
    }
    final needle = RegExp(RegExp.escape(query), caseSensitive: false, unicode: true);
    var cursor = before;
    var scanned = 0;
    final hits = <ArchiveSearchHit>[];
    final filter = switch (ownerKind) {
      'character' => ' AND s.group_id IS NULL AND s.character_id = ?',
      'group' => ' AND s.group_id = ?',
      _ => '',
    };
    ArchiveMatcherPool? pool;
    var tryWorkers = _workerCount > 0;
    try {
      while (scanned < _scanBudget) {
        final rows = await db
            .customSelect(
              'SELECT m.rowid AS archive_row, m.id, m.position, m.sender, m.is_user, '
              'm.swipes, m.swipe_index, m.metadata, m.swipe_metadata, s.id AS session_id, '
              's.name AS session_name, s.created_at AS session_created_at, c.id AS character_id, c.name AS character_name, '
              'g.id AS group_id, g.name AS group_name '
              'FROM messages m JOIN sessions s ON s.id = m.session_id '
              'LEFT JOIN characters c ON c.id = s.character_id AND c.deleted_at IS NULL '
              'LEFT JOIN groups g ON g.id = s.group_id AND g.deleted_at IS NULL '
              'WHERE m.deleted_at IS NULL AND s.deleted_at IS NULL '
              'AND ((s.group_id IS NULL AND c.id IS NOT NULL) OR g.id IS NOT NULL)'
              '$filter${cursor != null ? ' AND m.rowid < ?' : ''} '
              'ORDER BY m.rowid DESC LIMIT ?',
              variables: [
                if (ownerId != null) Variable.withString(ownerId),
                if (cursor != null) Variable.withInt(cursor),
                Variable.withInt(math.min(_scanPageSize, _scanBudget - scanned)),
              ],
            )
            .get();
        if (rows.isEmpty) return ArchiveSearchPage(hits, null, scanned: scanned);
        // Common terms normally fill the result page before reaching this
        // threshold. CPU-heavy sparse scans may lease two workers, never a
        // second SQLite reader; retain exact ordering on the caller isolate.
        List<String?>? snippets;
        if (tryWorkers && scanned >= 512) {
          try {
            pool ??= await ArchiveMatcherPool.acquire(_workerCount);
            if (pool == null) {
              tryWorkers = false;
            } else {
              snippets = await pool.match(query, rows.map(_matchInput).toList());
            }
          } catch (_) {
            pool?.close();
            pool = null;
            tryWorkers = false; // Safe serial fallback for the remaining scan.
          }
        }
        for (var i = 0; i < rows.length; i++) {
          final row = rows[i];
          scanned++;
          cursor = row.read<int>('archive_row');
          final snippet = snippets == null ? archiveMatchSnippet(_matchInput(row), needle) : snippets[i];
          if (snippet == null) continue;
          final groupId = row.readNullable<String>('group_id');
          final owner = groupId != null
              ? ArchiveSearchOwner(groupId, row.read<String>('group_name'), 'group')
              : ArchiveSearchOwner(row.read<String>('character_id'), row.read<String>('character_name'), 'character');
          final name = row.readNullable<String>('session_name')?.trim();
          hits.add(
            ArchiveSearchHit(
              messageId: row.read<String>('id'),
              position: row.read<int>('position'),
              sessionId: row.read<String>('session_id'),
              sessionName: name == null || name.isEmpty ? 'Conversation' : name,
              sessionDate: row.read<DateTime>('session_created_at').toLocal().toIso8601String().substring(0, 10),
              owner: owner,
              sender: row.read<String>('sender'),
              snippet: snippet,
            ),
          );
          if (hits.length == limit) {
            return ArchiveSearchPage(hits, cursor, scanned: scanned);
          }
        }
        if (rows.length < _scanPageSize) return ArchiveSearchPage(hits, null, scanned: scanned);
      }
      // Even a sparse query scans at most this many messages per request; the UI
      // can continue searching older messages without discarding earlier hits.
      return ArchiveSearchPage(hits, cursor, scanned: scanned);
    } finally {
      pool?.close();
    }
  }

  /// A user-facing page may require several bounded local scans. Continue
  /// automatically across sparse or empty chunks, carrying the exact remaining
  /// result limit and cursor. A cancelled or superseded operation never
  /// publishes its in-flight result and never starts another chunk.
  Future<void> scanPage(
    String query, {
    String? ownerKind,
    String? ownerId,
    int? before,
    required bool Function() isActive,
    required void Function(ArchiveSearchPage chunk) onChunk,
  }) async {
    var remaining = archivePageSize;
    var cursor = before;
    while (isActive()) {
      final chunk = await search(query, ownerKind: ownerKind, ownerId: ownerId, before: cursor, limit: remaining);
      if (!isActive()) return;
      onChunk(chunk);
      remaining -= chunk.hits.length;
      cursor = chunk.nextCursor;
      if (remaining == 0 || cursor == null) return;
      // Give the UI an opportunity to draw progress and handle cancellation
      // instead of monopolizing the event loop across the whole archive.
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
  }

  /// Recheck by immutable message ID when opening a saved hit: positions can
  /// shift after a deletion. The index is among live rows, not the raw offset.
  Future<int?> liveIndex(ArchiveSearchHit hit) => indexFor(hit.sessionId, hit.messageId);

  Future<int?> indexFor(String sessionId, String messageId) async {
    final row = await db
        .customSelect(
          'SELECT (SELECT COUNT(*) FROM messages p WHERE p.session_id = m.session_id '
          'AND p.deleted_at IS NULL AND p.position < m.position) AS message_index '
          'FROM messages m JOIN sessions s ON s.id = m.session_id WHERE m.id = ? '
          'AND m.session_id = ? AND m.deleted_at IS NULL AND s.deleted_at IS NULL',
          variables: [Variable.withString(messageId), Variable.withString(sessionId)],
        )
        .getSingleOrNull();
    return row?.read<int>('message_index');
  }

  static ArchiveMatchInput? _matchInput(QueryRow row) {
    try {
      return (
        row.read<String>('swipes'),
        row.read<int>('swipe_index'),
        row.readNullable<String>('metadata'),
        row.readNullable<String>('swipe_metadata'),
        row.read<String>('sender'),
        row.read<bool>('is_user'),
      );
    } on TypeError {
      return null;
    }
  }
}
