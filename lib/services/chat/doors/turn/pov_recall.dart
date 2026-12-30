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
