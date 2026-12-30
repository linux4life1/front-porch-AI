// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:front_porch_ai/database/database.dart' show AppDatabase, AppDatabaseChatQueries;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/memory_service.dart';

import 'speaker_history.dart';

/// Embeddings locate a window. For stamped events use the current variant,
/// never a cached quotation from before an edit or a swipe.
Future<RetrievedMemory?> projectRecall(
  RetrievedMemory hit,
  SpeakerHistory view,
  int base,
  String? group,
  AppDatabase db,
  String ownKey,
) async {
  if (hit.sessionId == 'databank') {
    return ownKey.isNotEmpty && hit.characterId == ownKey ? hit : null;
  }
  final start = hit.positionStart;
  final end = hit.positionEnd;
  if (start < 0 || end < start || end - start >= 256 || hit.sessionId.isEmpty) {
    return null;
  }
  final lines = <String>[];
  if (hit.sessionId == view.sessionId) {
    if (!view.rangeVisible(start - base, end - base)) return null;
    final window = view.messages.getRange(start - base, end - base + 1);
    if (window.every((m) => m.activeMetadata?['povEvent'] == null)) return hit;
    for (final m in window) {
      if (!m.isStatusBanner) lines.add(m.toPromptHistoryLine());
    }
  } else {
    if (group == null || group.isEmpty) return null;
    final session = await db.getSessionById(hit.sessionId);
    if (session == null || session.deletedAt != null || session.groupId != group) {
      return null;
    }
    final rows = await db.getMessagesBeforePosition(hit.sessionId, end + 1, limit: end - start + 1);
    if (rows.length != end - start + 1) return null;
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      if (row.position != start + i || row.characterId == '__director__') return null;
      Object? swipes;
      Object? variants;
      try {
        swipes = jsonDecode(row.swipes);
        variants = jsonDecode(row.swipeMetadata ?? 'null');
      } on FormatException {
        return null;
      }
      final idx = row.swipeIndex;
      if (swipes is! List || idx < 0 || idx >= swipes.length || swipes[idx] is! String) {
        return null;
      }
      Object? meta;
      if (variants is List && idx < variants.length) {
        meta = variants[idx];
      } else if (variants == null && swipes.length == 1) {
        try {
          meta = jsonDecode(row.metadata ?? 'null');
        } on FormatException {
          return null;
        }
      }
      if (meta is! Map) return null;
      final audience = meta['group_audience'];
      final hidden = meta['povHidden'];
      if (audience is! List ||
          !audience.contains(view.speakerId) ||
          (hidden is Map && hidden.containsKey(view.speakerId))) {
        return null;
      }
      final message = ChatMessage(
        text: swipes[idx],
        sender: row.sender,
        characterId: row.characterId,
        isUser: row.isUser,
      );
      lines.add(message.toPromptHistoryLine());
    }
  }
  if (lines.isEmpty) return null;
  return RetrievedMemory(
    content: lines.join('\n'),
    characterId: hit.characterId,
    sessionId: hit.sessionId,
    positionStart: start,
    positionEnd: end,
    score: hit.score,
  );
}

/// A mixed window is only a locator. For direct questions we can recover
/// individual current-chat observations that have their own audience proof.
/// Never infer attendance from a neighbouring row, another take or the index.
List<RetrievedMemory> witnessedQuestionRows(
  RetrievedMemory hit,
  SpeakerHistory view,
  int base,
  Set<String> readableThisChat,
) {
  final start = hit.positionStart;
  final end = hit.positionEnd;
  if (view.sessionId.isEmpty ||
      view.speakerId.isEmpty ||
      hit.sessionId != view.sessionId ||
      hit.sessionId == 'databank' ||
      !readableThisChat.contains(hit.characterId) ||
      base < 0 ||
      start < base ||
      end < start ||
      end - start >= 256 ||
      end - base >= view.messages.length) {
    return const [];
  }
  final rows = <RetrievedMemory>[];
  for (var pos = start; pos <= end; pos++) {
    final index = pos - base;
    if (!view.canCite(index)) continue;
    final row = view.messages[index];
    final take = row.swipeIndex;
    // For a multi-take row, hydration of a legacy envelope alone may
    // produce a single metadata entry even when swipe zero has no proof.
    if (row.isStatusBanner ||
        row.swipeMetadata.length != row.swipes.length ||
        take < 0 ||
        take >= row.swipes.length) {
      continue;
    }
    // activeMetadata can fall back to the envelope of another swipe.
    final meta = row.swipeMetadata[take];
    final event = meta?['povEvent'];
    final audience = meta?['group_audience'];
    final hidden = meta?['povHidden'];
    if (event is! String ||
        event.trim().isEmpty ||
        audience is! List ||
        !audience.every((id) => id is String && id.isNotEmpty) ||
        !audience.contains(view.speakerId) ||
        (hidden != null &&
            (hidden is! Map || hidden.containsKey(view.speakerId)))) {
      continue;
    }
    rows.add(
      RetrievedMemory(
        content: row.toPromptHistoryLine(),
        characterId: hit.characterId,
        sessionId: hit.sessionId,
        positionStart: pos,
        positionEnd: pos,
        score: hit.score,
      ),
    );
  }
  return rows;
}
