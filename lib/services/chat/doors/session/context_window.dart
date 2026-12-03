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

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/database/database.dart' hide AvatarImage, World;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';

import 'session_store.dart';

class ContextWindow {
  ContextWindow(this._d, this._store);

  final SessionDeps _d;
  final SessionStore _store;

  ChatSessionState get _session => _d.session;
  AppDatabase get _db => _d.services.db();
  SessionHistoryWindow get _history => _store.history;

  bool get isBackfillingHistory => _history.isBackfilling;
  bool get hasOlderHistory => _history.hasMore;

  Future<bool> hasMultipleSavedSessions(CharacterCard card) async {
    final id = card.dbId;
    if (id == null) return true;
    return (await _db.countSessionsForCharacter(id)) > 1;
  }

  Future<void> awaitHistoryHydrated() async {
    final pending = _history.backfill;
    if (pending != null) await pending;
  }

  Future<int?> resolveHydratedIndex(int messageIndex) async {
    if (messageIndex < 0 || messageIndex >= _session.messages.length) {
      return null;
    }
    final abs = persistMessagePosition(base: _history.basePosition, index: messageIndex);
    await awaitHistoryHydrated();
    if (abs < 0 || abs >= _session.messages.length) return null;
    return abs;
  }

  Future<ChatFindOutcome> findInTranscript(String query, {bool regexMode = false, bool caseSensitive = false}) async {
    final epoch = _history.epoch;
    final sessionId = _session.currentSessionId;
    if (sessionId == null) return const ChatFindOutcome();
    final spec = compileChatQuery(query, regexMode: regexMode, caseSensitive: caseSensitive);
    if (spec.bad) return const ChatFindOutcome(badPattern: true);
    await awaitHistoryHydrated();
    if (epoch != _history.epoch || _session.currentSessionId != sessionId) {
      return const ChatFindOutcome(stale: true);
    }
    final visible = [
      for (final m in _session.messages) (text: m.isStatusBanner ? '' : m.displayText, sender: m.sender),
    ];
    final List<ChatFindMatch>? matches;
    try {
      matches = regexMode || spec.wordBounded
          ? await scanTranscriptBounded(visible, query, regexMode: regexMode, caseSensitive: caseSensitive)
          : scanTranscript(visible, spec);
    } on StateError catch (e) {
      debugPrint('find-in-chat: $e');
      return const ChatFindOutcome(badPattern: true);
    }
    if (epoch != _history.epoch || _session.currentSessionId != sessionId) {
      return const ChatFindOutcome(stale: true);
    }
    if (matches == null) {
      return ChatFindOutcome(tooSlow: true, totalMessages: visible.length);
    }
    return ChatFindOutcome(matches: matches, capped: matches.length >= kFindMatchCap, totalMessages: visible.length);
  }

  Future<int> countAllMessages() async {
    final sessionId = _session.currentSessionId;
    if (sessionId == null) return 0;
    return _db.countMessagesForSession(sessionId);
  }
}
