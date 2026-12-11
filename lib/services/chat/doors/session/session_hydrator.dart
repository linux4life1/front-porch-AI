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

import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/database/database.dart' hide AvatarImage, World;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/utils/utils.dart';

import 'session_store.dart';

class SessionHydrator {
  SessionHydrator(this._d, this._store);

  final SessionDeps _d;
  final SessionStore _store;

  ChatSessionState get _session => _d.session;
  SessionServices get _s => _d.services;
  AppDatabase get _db => _s.db();
  SessionHistoryWindow get _history => _store.history;

  Future<void> openSessionMessages(String sessionId) async {
    if (_history.backfill != null && _history.backfillSessionId == sessionId && _session.messages.isNotEmpty) {
      debugPrint(
        '[ChatOpen] keep tail; archive load already running '
        'session=$sessionId n=${_session.messages.length}',
      );
      return;
    }
    final sw = Stopwatch()..start();
    _history.reset();
    final tail = await _db.getMessagesTailForSession(sessionId, kSessionOpenWindow);
    _store.computeAbsenceGap(tail);
    _session.messages.clear();
    hydrateMessagesFromRows(tail);
    if (tail.isNotEmpty) {
      _history.basePosition = tail.first.position;
      _history.hasMore = tail.first.position > 0;
    }
    debugPrint(
      '[ChatOpen] tail ${sw.elapsedMilliseconds}ms '
      'n=${tail.length} base=${_history.basePosition} '
      'hasMore=${_history.hasMore} session=$sessionId',
    );
    if (_history.hasMore) {
      final epoch = _history.epoch;
      _history.backfillSessionId = sessionId;
      _history.backfill = _runBackgroundBackfill(sessionId, epoch);
    }
  }

  Future<void> _runBackgroundBackfill(String sessionId, int epoch) async {
    while (_store.isLoadingSession && epoch == _history.epoch && _session.currentSessionId == sessionId) {
      await Future<void>.delayed(Duration.zero);
    }
    if (epoch != _history.epoch || _session.currentSessionId != sessionId) {
      return;
    }
    await Future<void>.delayed(Duration.zero);
    final sw = Stopwatch()..start();
    var pages = 0;
    try {
      while (_history.hasMore && epoch == _history.epoch && _session.currentSessionId == sessionId) {
        final more = await _prependOlderPage(sessionId, epoch);
        if (!more) break;
        pages++;
        await Future<void>.delayed(Duration.zero);
      }
    } finally {
      if (epoch == _history.epoch) {
        _history.backfill = null;
        if (!_history.hasMore) _d.notify();
      }
      debugPrint(
        '[ChatOpen] backfill ${sw.elapsedMilliseconds}ms '
        'pages=$pages n=${_session.messages.length} session=$sessionId',
      );
    }
  }

  Future<bool> _prependOlderPage(String sessionId, int epoch) async {
    if (!_history.hasMore) return false;
    final older = await _db.getMessagesBeforePosition(sessionId, _history.basePosition, limit: kSessionOlderPage);
    if (epoch != _history.epoch || _session.currentSessionId != sessionId) {
      return false;
    }
    if (older.isEmpty) {
      _history.hasMore = false;
      _history.basePosition = 0;
      return false;
    }
    final kept = List<ChatMessage>.from(_session.messages);
    _session.messages.clear();
    hydrateMessagesFromRows(older);
    _session.messages.addAll(kept);
    _history.basePosition = older.first.position;
    _history.hasMore = older.length == kSessionOlderPage && older.first.position > 0;
    try {
      _s.clockReader().backfillLoadedSlotClocks();
    } catch (e, st) {
      debugPrint('[Clock] page backfill failed: $e\n$st');
    }
    return _history.hasMore;
  }

  Future<void> loadOlderHistory({int count = kSessionOlderPage}) async {
    if (_history.isBackfilling) return;
    final sid = _session.currentSessionId;
    if (sid == null || !_history.hasMore) return;
    await _prependOlderPage(sid, _history.epoch);
    _d.notify();
  }

  void hydrateMessagesFromRows(List<Message> dbMessages) {
    final storage = _s.storage;
    final compiledRules = _store.genSettings.resolveOutputSanitizerEnabled(storage) && storage.generationSettings.sanitiseExistingHistory
        ? compileSanitizerRules(_store.genSettings.resolveOutputSanitizerRules(storage))
        : const <CompiledSanitizerRule>[];
    for (final m in dbMessages) {
      List<String> swipes;
      try {
        swipes = List<String>.from(jsonDecode(m.swipes));
      } catch (_) {
        swipes = [''];
      }

      final metadata = m.metadata == null
          ? null
          : Map<String, dynamic>.from(jsonDecode(m.metadata!));
      final isTranscriptOnly = metadata?.remove(kTranscriptOnlySpeakerKey) == true;
      final swipeMetadata = m.swipeMetadata == null
          ? null
          : (jsonDecode(m.swipeMetadata!) as List<dynamic>)
                .map(
                  (e) => e == null ? null : Map<String, dynamic>.from(e as Map),
                )
                .toList();
      if (!m.isUser && m.sender != 'System' && compiledRules.isNotEmpty) {
        for (var i = 0; i < swipes.length; i++) {
          final fields = (swipeMetadata?.elementAtOrNull(i)) ?? metadata;
          // Scenario prose was finalized already. A new regex cannot turn
          // a saved transcript into a fresh rewrite when the chat reopens.
          if (fields?['presentation'] != scenarioPresentation) {
        swipes[i] = sanitizeOutputCompiled(swipes[i], compiledRules);
          }
        }
      }

      List<int> swipeDurations;
      try {
        swipeDurations = List<int>.from((jsonDecode(m.swipeDurations) as List).map((e) => (e as num).toInt()));
      } catch (_) {
        swipeDurations = [0];
      }

      final safeSwipeIndex = (m.swipeIndex >= 0 && m.swipeIndex < swipes.length) ? m.swipeIndex : 0;

      _session.messages.add(
        ChatMessage(
          text: swipes.isNotEmpty ? swipes[safeSwipeIndex] : '',
          sender: m.sender,
          isUser: m.isUser,
          characterId: m.characterId,
          swipes: swipes,
          swipeIndex: safeSwipeIndex,
          swipeDurations: swipeDurations,
          metadata: isTranscriptOnly && metadata?.isEmpty == true ? null : metadata,
          isTranscriptOnly: isTranscriptOnly,
          swipeMetadata: swipeMetadata,
        ),
      );
    }

    if (_session.messages.isNotEmpty) {
      _s.lorebook().scanLatest();
    }
    _s.cast().greetings.restoreGreetingIndex();
  }
}
