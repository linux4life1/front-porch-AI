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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/inner_life_days.dart';
import 'package:front_porch_ai/services/chat/doors/edits/edit_deps.dart';

class RegenTail {
  RegenTail(this._d);

  final EditDeps _d;

  ChatSessionState get _session => _d.session;
  EditServices get _s => _d.services;
  late final RealismScope _scope = _s.graph().scope;
  GroupChat? get _activeGroup => _session.activeGroup;

  CharacterCard? _resolveGroupSpeakerForMessage(ChatMessage msg) => resolveGroupSpeakerForMessage(_session.groupCharacters, msg);
  bool _isGuestAuthoredMessage(ChatMessage m) => _d.cast.isGuestAuthored(m);
  void _restoreRealismStateForSpeaker(ChatMessage msg) => _s.graph().restores.forSpeaker(msg);
  Future<void> _saveChat({bool replaceAll = false}) => _d.saveChat(replaceAll: replaceAll);
  void notifyListeners() => _d.notify();

  Future<CharacterCard?> dropFailedTurnLeftovers() async {
    final n = _session.messages.length;
    if (n < 2 || _session.messages.last.isUser || _session.messages.last.sender != 'System') {
      return null;
    }
    final ghost = _isFailedReplyGhost(_session.messages[n - 2]) ? _session.messages[n - 2] : null;
    final userAt = n - (ghost == null ? 2 : 3);
    if (userAt < 0 || !_session.messages[userAt].isUser) return null;
    _session.messages.removeRange(userAt + 1, n);
    if (ghost != null) await _s.objectives().revertTurn(ghost);
    await _saveChat(replaceAll: true);
    if (ghost == null || _activeGroup == null) return null;
    return _resolveGroupSpeakerForMessage(ghost);
  }

  bool _isFailedReplyGhost(ChatMessage m) =>
      !m.isUser &&
      m.sender != 'System' &&
      m.text.trim().isEmpty &&
      m.swipes.length == 1 &&
      m.activeMetadata?['is_generated_image'] != true &&
      !_isGuestAuthoredMessage(m);

  Future<void> mergeOrRestore({
    required ChatMessage lastMsg,
    required CharacterCard? regenGuest,
    required Map<String, dynamic>? preservedRejectedMeta,
    required int rejectedSwipeIndex,
    required int preGenLen,
  }) async {
    final appendedReply = _session.messages.length > preGenLen && !_session.messages.last.isUser && _session.messages.last.sender != 'System';
    if (!appendedReply) {
      final ghostIdx = _session.messages.indexWhere((m) => !m.isUser && m.sender != 'System' && m.text.isEmpty, preGenLen);
      if (ghostIdx >= 0) _session.messages.removeAt(ghostIdx);
      _session.messages.insert(preGenLen, lastMsg);
      _s.graph().clockReader.applyTipClock();
      if (regenGuest == null) {
        _restoreRealismStateForSpeaker(lastMsg);
        InnerLifeDays.restore(_scope, lastMsg);
        _s.graph().pocketsRewinds.restoreFromStamp(lastMsg, after: true);
      }
      notifyListeners();
      await _saveChat(replaceAll: true);
      return;
    }
    if (_session.messages.isNotEmpty && !_session.messages.last.isUser && _session.messages.last.sender != 'System') {
      final newText = _session.messages.last.text;
      final newMetadata = _session.messages.last.activeMetadata != null ? Map<String, dynamic>.from(_session.messages.last.activeMetadata!) : null;
      final newThinkingMs = _session.messages.last.thinkingDurationMs;
      final tempBefore = _session.messages.last.metadata?['pockets_before'];
      _session.messages.removeLast();
      if (tempBefore is Map) {
        lastMsg.metadata ??= {};
        lastMsg.metadata!['pockets_before'] = tempBefore;
      }
      lastMsg.swipes.add(newText);
      while (lastMsg.swipeDurations.length < lastMsg.swipes.length) {
        lastMsg.swipeDurations.add(0);
      }
      final newSwipeIndex = lastMsg.swipes.length - 1;
      lastMsg.swipeDurations[newSwipeIndex] = newThinkingMs;
      if (preservedRejectedMeta != null && rejectedSwipeIndex >= 0) {
        while (lastMsg.swipeMetadata.length <= rejectedSwipeIndex) {
          lastMsg.swipeMetadata.add(null);
        }
        lastMsg.swipeMetadata[rejectedSwipeIndex] = preservedRejectedMeta;
      }
      while (lastMsg.swipeMetadata.length <= newSwipeIndex) {
        lastMsg.swipeMetadata.add(null);
      }
      lastMsg.swipeIndex = newSwipeIndex;
      if (newMetadata != null) {
        lastMsg.swipeMetadata[newSwipeIndex] = newMetadata;
      }
      if (_scope.clockRunning()) {
        _s.graph().clockWriter.discoverAndPersistMessageBefore(lastMsg);
      }
      _session.messages.add(lastMsg);
      if (regenGuest == null) _restoreRealismStateForSpeaker(lastMsg);
      _s.graph().clockReader.applyTipClock();
      _scope.time().clearCapturedClock();
      await _saveChat();
      notifyListeners();
    }
  }
}
