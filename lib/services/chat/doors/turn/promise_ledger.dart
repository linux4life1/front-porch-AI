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

import 'dart:async';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/speaker_history.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';

class PromiseLedger {
  PromiseLedger(this._e);

  final TurnEngine _e;

  TurnDeps get _d => _e.deps;
  ChatSessionState get _session => _d.session;
  RealismGraph get _g => _d.doors.graph();
  SessionStore get _sessions => _d.doors.sessions();
  StorageService get _storageService => _d.services.storage;
  UserPersonaService get _userPersonaService => _d.services.personas;
  String _getCharacterIdFromCard(CharacterCard card) => _session.characterIdFor(card);

  SessionHistoryWindow get _history => _sessions.history;
  PromiseDebtService get _promiseDebtService => _g.promiseDebt;
  TimeService get _timeService => _g.time;

  Future<bool> resolvePromiseManually({required String characterId, required String cardId, required bool kept}) async {
    final sessionId = _session.currentSessionId;
    if (sessionId == null) return false;
    if (_e.isTurnBusy) return false;
    return _promiseDebtService.resolveManually(
      sessionId: sessionId,
      characterId: characterId,
      cardId: cardId,
      kept: kept,
      storyDay: _timeService.dayCount,
      storyClock: _timeService.storyClockIso,
    );
  }

  void maybeRunPromiseDebtPass(CharacterCard speaker) {
    if (!_storageService.realismSettings.promiseLedgerEnabled) return;
    if (!_storageService.memorySettings.journalEnabled) return;
    final sessionId = _session.currentSessionId;
    if (sessionId == null) return;
    final charId = _getCharacterIdFromCard(speaker);
    if (charId.isEmpty) return;

    // Reproject after the reply has been stamped. The pre-generation
    // snapshot lacks that reply. Keep original positions for receipts.
    final messages = _session.messages;
    final scoped = _storageService.memorySettings.groupPresenceContextEnabled &&
        _session.activeGroup != null &&
        _session.groupCharacters.any((m) => _getCharacterIdFromCard(m) == charId);
    final view = scoped
        ? SpeakerHistory(
            sessionId: sessionId,
            speakerId: charId,
            messages: List.of(messages),
            visible: _d.doors.cast().memory.speakerVisibility(speaker),
          )
        : null;
    if (view != null && !view.canCite(messages.length - 1)) return;
    // Filtering must not pull a stale commitment back into the last six.
    final exchange = view == null ? messages : [
      for (var i = messages.length > 6 ? messages.length - 6 : 0; i < messages.length; i++)
        if (view.canCite(i)) messages[i],
    ];
    final recent = recentExchange(exchange, take: 6);
    if (recent.trim().isEmpty) return;

    unawaited(
      _promiseDebtService.evaluateTurn(
        sessionId: sessionId,
        characterId: charId,
        characterName: speaker.name,
        userName: _userPersonaService.persona.name,
        recentExchange: recent,
        visible: view?.citationsVisible,
        receiptPosition: persistTipCite(base: _history.basePosition, length: _session.messages.length).firstOrNull,
        storyDay: _timeService.dayCount,
        storyClock: _timeService.storyClockIso,
      ),
    );
  }
}
