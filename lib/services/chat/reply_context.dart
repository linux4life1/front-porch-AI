// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Per-reply prompt record: the Context Viewer snapshot of the send that
// produced a reply, stored on that swipe's metadata so the user can inspect
// any reply, not only the last one.

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/context_viewer_snapshot.dart';

const kReplyContextKey = 'context_snapshot';

const kReplyContextTextKeep = 20;

ContextViewerSnapshot? replyContextOf(ChatMessage m) =>
    ContextViewerSnapshot.tryParse(m.activeMetadata?[kReplyContextKey]);

void trimReplyContextTexts(List<ChatMessage> messages, {int keep = kReplyContextTextKeep}) {
  final seenMeta = Set<Map>.identity();
  final seenRecord = Set<Map>.identity();
  final replaced = Map<Map, Map<String, dynamic>>.identity();
  var kept = 0;
  for (var i = messages.length - 1; i >= 0; i--) {
    final m = messages[i];
    final metas = [...m.swipeMetadata.reversed, m.metadata];
    for (final meta in metas) {
      if (meta == null || !seenMeta.add(meta)) continue;
      final record = meta[kReplyContextKey];
      if (record is! Map) continue;
      final already = replaced[record];
      if (already != null) {
        meta[kReplyContextKey] = already;
        continue;
      }
      if (!seenRecord.add(record)) continue;
      if (kept < keep) {
        kept++;
        continue;
      }
      final sections = record['sections'];
      if (sections is! Map || sections.isEmpty) continue;
      final trimmed = Map<String, dynamic>.from(record)..remove('sections');
      replaced[record] = trimmed;
      meta[kReplyContextKey] = trimmed;
    }
  }
}
