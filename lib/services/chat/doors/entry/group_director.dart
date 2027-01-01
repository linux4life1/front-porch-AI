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
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';

import 'entry_door.dart';

class GroupDirector {
  GroupDirector(this._door, this._d);

  final EntryDoor _door;
  final EntryDeps _d;

  ChatSessionState get _session => _d.session;
  EntryServices get _s => _d.services;
  CastDoor get _cast => _s.cast();
  GroupChat? get _activeGroup => _session.activeGroup;

  bool get observerMode => _session.groupManager?.observerMode ?? false;
  set observerMode(bool value) {
    _session.groupManager?.setObserverMode(value);
  }

  bool get directing => _activeGroup != null && observerMode;

  void resetDirectorModeToDefault() {
    _session.groupManager?.setObserverMode(_activeGroup?.directorMode ?? false);
    _cast.directorScene.hydrate(null); // a fresh chat starts with no directions
    _door.autoChat.clear();
  }

  set autoPlayActive(bool value) {
    if (value) {
      _session.groupManager?.startAutoPlay();
    } else {
      _session.groupManager?.stopAutoPlay();
    }
  }

  double get directorDelaySec => _session.groupManager?.directorDelaySec ?? 15.0;
  set directorDelaySec(double value) {
    if (_session.groupManager != null) {
      _session.groupManager!.directorDelaySec = value;
    }
  }

  double get savedDirectorDelay => _s.storage.ttsSettings.directorDelay;

  Future<void> setSavedDirectorDelay(double seconds) async {
    await _s.storage.ttsSettings.setDirectorDelay(seconds);
    directorDelaySec = _s.storage.ttsSettings.directorDelay;
    _d.notify();
  }

  bool get autoPlayActive => _session.groupManager?.autoPlayActive ?? false;

  CharacterCard? get nextCharacter => _d.services.send().speakers.nextScheduledSpeaker;

  void setObserverMode(bool value) {
    observerMode = value;
    _s.send().speakers.discardUnavailableScenarioHold();
    if (!value) {
      autoPlayActive = false;
    }
    if (_cast.guests.state.exitUndoUserStep) _cast.guests.clearExitUndo();
    if (_activeGroup != null) unawaited(_d.sessions().save()); // saved per chat
    _d.notify();
  }

  void startAutoPlay() {
    if (_activeGroup == null || !observerMode) return;
    final sessions = _d.sessions();
    if (_session.groupCharacters.every(
      (card) => sessions.scenarioFor(card) != null,
    )) {
      _cast.guests.setStatus(
        'Director auto-chat needs at least one Character in the cast.',
        isError: true,
      );
      return;
    }
    if (!_door.autoChat.resume()) {
      _door.autoChat.arm(_s.storage.ttsSettings.directorTurnBudget);
    }
    autoPlayActive = true;
    _d.notify();
    autoPlayNext();
  }

  void pauseAutoPlay() {
    if (!autoPlayActive) return;
    autoPlayActive = false;
    _door.autoChat.pause();
    _d.notify();
  }

  void stopAutoPlay() {
    autoPlayActive = false;
    _door.autoChat.clear();
    _d.notify();
  }

  bool get autoPlayPaused => directing && !autoPlayActive && _door.autoChat.paused;

  Future<void> autoPlayNext() async {
    if (!autoPlayActive || !observerMode || _activeGroup == null) return;
    if (_s.turn().isTurnBusy) return;

    _door.autoChat.turnRunning = true;
    try {
      await _s.turn().generate(GenerationMode.normal, scheduledGroupTurn: true);
    } finally {
      _door.autoChat.turnRunning = false;
    }
  }

  int? get autoChatTurnsLeft => autoPlayActive || autoPlayPaused ? _door.autoChat.remaining : null;

  int get savedDirectorTurnBudget => _s.storage.ttsSettings.directorTurnBudget;

  Future<void> setSavedDirectorTurnBudget(int turns) async {
    await _s.storage.ttsSettings.setDirectorTurnBudget(turns);
    _d.notify();
  }

  bool autoChatPausesAfter(ChatMessage reply) {
    final String why;
    if (replyAddressesUser(reply.displayText, _s.personas.persona.name)) {
      why = 'Auto-chat paused: ${reply.sender} spoke to you.';
    } else if (_door.autoChat.spend()) {
      why = 'Auto-chat paused: the run of turns is done.';
    } else {
      return false;
    }
    autoPlayActive = false;
    _door.autoChat.pause();
    _cast.guests.setStatus(why);
    _d.notify();
    return true;
  }
}
