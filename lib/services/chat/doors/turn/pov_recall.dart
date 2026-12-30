// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:front_porch_ai/database/database.dart' show AppDatabase, AppDatabaseChatQueries;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/rag_injection/rag_cover_receipt.dart';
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

/// An explicit reunion, shift check-in or timed follow-up can refer to
/// personal experience without repeating the words the player never heard.
class CutawayRecall {
  CutawayRecall._(this.now, {this.shift = false, this.topic, this.period});

  final DateTime now;
  final bool shift;
  final Set<String>? topic;
  final String? period;

  static final _reunion = RegExp(
    r"^(?:hey,? )?how(?: have|'ve) you been since (?:i last saw you|we last (?:met|spoke))\?$",
  );
  static final _work = RegExp(
    r'^(?:hey,? )?how (?:was (?:your shift|work)|did (?:your shift|work) go)(?: today)?\?$',
  );
  static final _followUp = RegExp(
    r'\bwhat (?:gave you trouble|went wrong|happened|held you up|was the problem) '
    r'(?:this (morning|afternoon|evening)|earlier today)(?:,? (?:before|after) [a-z ]{1,40})?\?$',
  );

  static Set<String> _subjects(String s) =>
      coverContentTokens(s.toLowerCase().replaceAll(RegExp(r"['’]s\b"), ''));

  static CutawayRecall? parse(
    List<ChatMessage> visible,
    String speaker,
    DateTime now,
  ) {
    final text = visible.last.displayText;
    if (text.length > 600) return null;
    final spoken = text
        .toLowerCase()
        .replaceAll('’', "'")
        .replaceAll(RegExp(r'\*[^*]*\*'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (_work.hasMatch(spoken)) return CutawayRecall._(now, shift: true);
    if (_reunion.hasMatch(spoken) && visible.length >= 2) {
      final last = visible[visible.length - 2];
      if (last.isPrivateCutaway && last.characterId == speaker) {
        return CutawayRecall._(now);
      }
    }
    final when = _followUp.firstMatch(spoken);
    if (when == null) return null;
    final lead = spoken.substring(0, when.start);
    if (lead.contains('?') ||
        RegExp(r'\b(?:north|south|east|west|\d+)\b').hasMatch(spoken)) {
      return null;
    }
    final topic = _subjects(lead).where((t) => t.length >= 6).toSet();
    return topic.isEmpty
        ? null
        : CutawayRecall._(now, topic: topic, period: when[1]);
  }

  /// Called only on individually witnessed rows left after Journal cover.
  /// Never score or quote the cached text of a mixed window.
  RetrievedMemory? match(RetrievedMemory row, SpeakerHistory view, int base) {
    final message = view.messages[row.positionStart - base];
    if (!message.isPrivateCutaway || message.characterId != view.speakerId) {
      return null;
    }
    final meta = message.swipeMetadata[message.swipeIndex]!;
    final audience = meta['group_audience'];
    final scene = meta['povCutaway'];
    if (audience is! List ||
        audience.length != 1 ||
        scene is! Map ||
        scene['sceneTime'] is! String ||
        scene['phase'] is! String) {
      return null;
    }
    final time = DateTime.tryParse(scene['sceneTime']);
    if (time == null ||
        time.isAfter(now) ||
        time.year != now.year ||
        time.month != now.month ||
        time.day != now.day) {
      return null;
    }
    if (shift &&
        (scene['label'] != 'At work' ||
            !(scene['phase'] as String).startsWith('shift-'))) {
      return null;
    }
    // Keep the real author before the first colon. The memory formatter
    // otherwise interprets the hour in the timestamp as a speaker label.
    final passage = message.promptText.split('\n\n').first.replaceAll('\n', ' ').trim();
    if (passage.isEmpty || passage.length > 800) return null;
    final subjects = topic;
    if (subjects != null) {
      final hour = time.hour;
      final part = hour < 12
          ? 'morning'
          : hour < 18
          ? 'afternoon'
          : 'evening';
      if (period != null && period != part) return null;
      final body = _subjects(passage);
      if (!subjects.any(body.contains)) return null;
    }
    final stamp = time.toIso8601String().substring(11, 16);
    return RetrievedMemory(
      content: '${message.sender}: [Earlier today, $stamp] $passage',
      characterId: row.characterId,
      sessionId: row.sessionId,
      positionStart: row.positionStart,
      positionEnd: row.positionEnd,
      score: row.score,
    );
  }
}
