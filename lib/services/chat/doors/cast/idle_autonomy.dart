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
import 'package:front_porch_ai/services/chat/doors/cast/cast_deps.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/storage/settings/generation_settings.dart';

class IdleAutonomy {
  IdleAutonomy(this._d);

  final CastDeps _d;

  Timer? _idleTimer;

  String? pendingIdleCue;
  bool autoResponseInProgress = false;

  bool hasCompletedExchange = false;

  int consecutiveAutoResponses = 0;

  TurnEngine get _turn => _d.turn();
  GenerationSettings get _gen => _d.storage.generationSettings;

  bool get _hasIdleSpeaker {
    final send = _d.send();
    final sessions = send.deps.doors.sessions();
    final session = _d.session;
    final speaker = session.activeGroup == null ? session.activeCharacter : send.speakers.upcomingGroupSpeaker;
    if (session.activeGroup != null && _d.storage.memorySettings.groupPresenceContextEnabled && !send.idle.canStageGroupTurn(speaker)) {
      return false;
    }
    if (speaker != null) return sessions.scenarioFor(speaker) == null;
    // Random turn order may have no preview until the speaker is picked.
    return session.activeGroup != null &&
        session.groupCharacters.any(
          (card) => sessions.scenarioFor(card) == null,
        );
  }

  void pauseDynamicResponses() {
    cancelIdleTimer();
  }

  void resumeDynamicResponses() {
    if (!_gen.dynamicResponses) return;
    if (!hasCompletedExchange) return;
    if (_d.life.disposed) return;
    resetIdleTimer();
  }

  void debugFireIdleTimerForTest() => _onIdleTimerFired();

  void resetIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = null;
    if (!_gen.dynamicResponses) return;
    if (!hasCompletedExchange || !_hasIdleSpeaker) return;
    if (autoResponseInProgress) {
      final cooldown = _gen.dynamicResponseInterval * 2;
      _idleTimer = Timer(Duration(seconds: cooldown), _onIdleTimerFired);
      return;
    }
    final interval = _gen.dynamicResponseInterval;
    _idleTimer = Timer(Duration(seconds: interval), _onIdleTimerFired);
  }

  void cancelIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = null;
    pendingIdleCue = null;
    autoResponseInProgress = false;
    consecutiveAutoResponses = 0;
  }

  void _onIdleTimerFired() {
    if (_d.life.disposed || !_hasIdleSpeaker) return;
    if (_turn.isTurnBusy) {
      resetIdleTimer();
      return;
    }
    if (_d.tts()?.isSpeaking ?? false) {
      resetIdleTimer();
      return;
    }
    if (!_d.lanes().mouth.isReady) {
      resetIdleTimer();
      return;
    }
    if (consecutiveAutoResponses >= _gen.dynamicResponseMaxMessages) {
      return;
    }

    final staged = _d.send().idle.stage();
    pendingIdleCue = staged.cue;
    autoResponseInProgress = true;
    consecutiveAutoResponses++;

    _turn
        .generate(GenerationMode.normal, forceSpeaker: staged.speaker, autonomous: true)
        .then((_) {
          pendingIdleCue = null;
          resetIdleTimer();
          autoResponseInProgress = false;
        })
        .catchError((_) {
          pendingIdleCue = null;
          autoResponseInProgress = false;
          resetIdleTimer();
        });
  }
}
