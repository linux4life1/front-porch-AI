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

import 'package:front_porch_ai/services/chat/scenario_opening.dart';
import 'package:front_porch_ai/services/chat/scenario_speech.dart';
import 'package:front_porch_ai/database/database.dart' show AppDatabaseChatQueries;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/edits/edit_deps.dart';
import 'slop_exceptions.dart';

class MessageEditor {
  MessageEditor(this._d);

  final EditDeps _d;

  ChatSessionState get _session => _d.session;
  EditServices get _s => _d.services;
  GroupChat? get _activeGroup => _session.activeGroup;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;
  bool get _isTurnBusy => _d.engine().isTurnBusy;
  SessionHistoryWindow get _history => _s.history();

  String _getCharacterIdFromCard(CharacterCard c) => _d.characterIdFor(c);
  CharacterCard? _resolveGroupSpeakerForMessage(ChatMessage msg) => resolveGroupSpeakerForMessage(_groupCharacters, msg);
  Future<void> _saveChat({bool replaceAll = false}) => _d.saveChat(replaceAll: replaceAll);
  void notifyListeners() => _d.notify();

  Future<void> edit(int index, String newText) async {
    if (index >= 0 && index < _session.messages.length) {
      final msg = _session.messages[index];
      if (msg.isScenarioProse && msg.text != newText) {
        // A legacy swipe may share its metadata with the original reply.
        final audio = {...?msg.activeMetadata}..remove(castChoicesKey)..remove(castBreaksKey);
        if ((audio[kGreetingIndexMetadataKey] ?? 0) == 0) audio.remove(openingChoicesKey);
        msg.activeMetadata = audio;
      }
      if (msg.text != newText) _s.graph().restores.rewindInner(index);
      msg.editRevision++;
      msg.text = newText;
      msg.metadata?.remove(kAtMentionRawTextMeta);
      msg.activeMetadata?.remove(kAtMentionRawTextMeta);
      _s.graph().timeline.invalidateFrom(persistMessagePosition(base: _history.basePosition, index: index));
      await _saveChat();
      notifyListeners();
    }
  }

  Future<void> reloadCurrentSession() async {
    if (_session.currentSessionId == null) return;
    debugPrint(
      '[Chat] 🔄 reloadCurrentSession: reloading session ${_session.currentSessionId} '
      '(currently ${_session.messages.length} messages in memory)',
    );
    await _d.sessions().loader.loadSession(_session.currentSessionId!);
  }

  void clearChat() async {
    debugPrint('[Chat] 🟡 clearChat: clearing ${_session.messages.length} messages');
    _session.messages.clear();
    _s.graph().restores.rewindInner(0);
    await _saveChat();
    notifyListeners();
  }

  bool _deletingSessions = false;

  Future<void> deleteSession(
    String sessionId, {
    bool startReplacement = true,
  }) => deleteSessions([sessionId], startReplacement: startReplacement);

  /// Delete exactly the requested conversations before selecting a survivor.
  /// Detach the deleted active session before calling loadSession/startNewChat:
  /// those entry points save the previous transcript, which otherwise resurrects it.
  Future<void> deleteSessions(
    Iterable<String> sessionIds, {
    bool startReplacement = true,
  }) async {
    final ids = sessionIds.where((id) => id.isNotEmpty).toSet();
    if (ids.isEmpty) return;
    final store = _d.sessions();
    if (_deletingSessions) {
      throw StateError('Chat deletion is already in progress.');
    }
    if (store.isLoadingSession || store.chatSwitches > 0) {
      throw StateError(
        'Wait for the chat to finish opening before deleting it.',
      );
    }
    final deletingActive = ids.contains(_session.currentSessionId);
    // A stalled model stream need not ever finish. Reject the entire batch
    // promptly rather than await cancellation while a selected chat is live.
    // The user can Stop or let the turn settle, then confirm the same selection.
    if (deletingActive && _isTurnBusy) {
      throw StateError('Wait for the current turn to finish before deleting this chat.');
    }
    _deletingSessions = true;
    store.chatSwitches++;
    store.deletingSessionIds.addAll(ids);
    try {
      // A pending save must not write back into a conversation after deletion.
      if (deletingActive) {
        _d.cast.stopIdleForDeletedChat();
        await _d.cast.invalidateGreetingEval();
        if (_isTurnBusy) {
          throw StateError('Wait for the current turn to finish before deleting this chat.');
        }
        _d.engine().progress.generationEpoch++;
        _d.engine().bumpMemoryEpoch();
      }
      await store.saveChain;
      await _s.db().transaction(() async {
        for (final id in ids) {
          await _s.db().deleteSessionById(id);
        }
      });

      // Remove local editing preferences alongside deleted conversations.
      for (final id in ids) {
        try {
          await SlopExceptionStore(_s.storage()).clear(id);
        } catch (_) {
          debugPrint('[Chat] Could not remove local intentional-phrase preferences.');
        }
      }
      if (ids.contains(_session.currentSessionId)) {
        _session.currentSessionId = null;
        _session.messages.clear();
        _history.reset();
        store.today.clearTodayPointer();
        if (startReplacement) {
          final remaining = await store.loader.getSessions();
          if (remaining.isEmpty) {
            await store.loader.startNewChat();
          } else {
            await store.loader.loadSession(remaining.first['id'] as String);
          }
        }
      }
    } finally {
      store.deletingSessionIds.removeAll(ids);
      store.chatSwitches--;
      _deletingSessions = false;
      notifyListeners();
    }
  }

  Future<void> deleteMessage(int index) async {
    if (index < 0 || index >= _session.messages.length) return;
    if (_isTurnBusy && index == _session.messages.length - 1) return;
    final dbPos = persistMessagePosition(base: _history.basePosition, index: index);
    final wasTail = index == _session.messages.length - 1;
    if (!wasTail && _history.hasMore) {
      await _d.sessions().window.awaitHistoryHydrated();
      index = dbPos;
      if (index < 0 || index >= _session.messages.length) return;
      if (_isTurnBusy && index == _session.messages.length - 1) return;
    }
    final duringTurn = _isTurnBusy;
    if (index >= 0 && index < _session.messages.length) {
      final deleted = _session.messages[index];

      final deletedSpeaker = (!deleted.isUser && deleted.sender != 'System') ? _resolveGroupSpeakerForMessage(deleted) : null;
      final String? deletedSid = (_activeGroup != null && deletedSpeaker != null) ? _getCharacterIdFromCard(deletedSpeaker) : null;
      final needsBeforeDelete = _d.engine().stops.needsBeforeDelete(deletedSid);
      final presentBeforeDelete = _s.graph().needsRewinds.capturePresentBeforeDelete(deleted);

      _session.messages.removeAt(index);

      _s.graph().timeline.invalidateFrom(dbPos);

      if (!deleted.isPrivateCutaway) {
        if (!duringTurn) _restoreRealismAfterDelete(deleted, wasTail: wasTail);

        if (_activeGroup != null &&
            !deleted.isUser &&
            deleted.sender != 'System' &&
            deleted.activeMetadata?['realism_state'] is Map &&
            deletedSid != null &&
            (_session.messages.isEmpty || _resolveGroupSpeakerForMessage(_session.messages.last) != deletedSpeaker)) {
          _rewindDeletedGroupSpeaker(deletedSid, useUserBaseline: wasTail);
        }

        _s.graph().needsRewinds.revertForDeletedMessage(
          deleted,
          needsBeforeDelete,
          following: _session.messages.skip(index),
          groupSid: deletedSid,
          presentBeforeDelete: presentBeforeDelete,
        );

        if (!deleted.isUser && deleted.sender != 'System') {
          _d.engine().stops.rewindPocketsForDeletedMessage(deleted, wasTail: wasTail);
          if (wasTail && !duringTurn) {
            await _s.objectives().revertTurn(deleted);
          }
          if (!duringTurn) {
            _s.graph().clockWriter.applyClockAfterDelete(deleted, wasTail: wasTail);
            if (wasTail) _s.graph().afterglow.restoreBeforeBeat(deleted);
          }
        }
      }

      _s.graph().restores.rewindInner(index, deleted: deleted);
      if (wasTail && _history.hasMore) {
        await _saveChat(replaceAll: false);
        final sid = _session.currentSessionId;
        if (sid != null) {
          await _s.db().deleteMessagesAtPosition(sid, dbPos);
        }
      } else {
        await _saveChat(replaceAll: true);
      }
      notifyListeners();
    }
  }

  void _rewindDeletedGroupSpeaker(String speakerId, {required bool useUserBaseline}) {
    final graph = _s.graph();
    for (final message in _session.messages.reversed) {
      if (message.isUser || message.activeMetadata?['realism_state'] is! Map) continue;
      final speaker = _resolveGroupSpeakerForMessage(message);
      if (speaker != null && _getCharacterIdFromCard(speaker) == speakerId) {
        graph.restores.keepingLiveSpeaker(() => graph.restores.forSpeaker(message, restoreClock: false));
        return;
      }
    }
    if (!useUserBaseline) return;
    final user = _session.messages.reversed.where((message) => message.isUser).firstOrNull;
    final bySpeaker = user?.metadata?[kRealismPreTurnBySpeaker];
    final trust = bySpeaker is Map ? bySpeaker[speakerId] : null;
    if (trust is! Map || trust['trustLevel'] is! num) return;

    graph.restores.keepingLiveSpeaker(() {
      graph.dance.loadIntoScalars(speakerId);
      graph.relationship.restoreTrustJudgeStateForRevert(trust);
      graph.dance.saveScalarsIntoGroup(speakerId);
    });
  }

  void _restoreRealismAfterDelete(ChatMessage deleted, {required bool wasTail}) {
    if (_session.messages.isEmpty) return;
    final last = _session.messages.last;
    final scoredReplyGone =
        wasTail && _activeGroup == null && last.isUser && deleted.activeMetadata?['realism_state'] is Map && !_d.cast.isGuestAuthored(deleted);
    if (!scoredReplyGone) {
      _s.graph().restores.forSpeaker(last, restoreClock: false);
      return;
    }
    if (_d.send().tryAgain.rewindToLastAcceptedReply()) return;
    final stamp = last.metadata?[kRealismPreTurn];
    if (stamp is Map) {
      _d.send().tryAgain.restoreScoredRegisters(Map<String, dynamic>.from(stamp));
    }
  }
}
