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
import 'package:front_porch_ai/services/chat/doors/controls/controls_door.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';

import 'send_spine.dart';

class ChanceReveal {
  ChanceReveal(this._s);

  final SendSpine _s;

  ChanceTime get _chance => _s.controls.chance;
  ChaosModeService get _chaosModeService => _s.graph.chaos;
  CharacterCard? get nextCharacter => _s.entry.director.nextCharacter;
  CharacterCard? get activeCharacter => _s.session.activeCharacter;
  void notifyListeners() => _s.notify();

  bool get chanceTimePendingTrigger => _chance.pendingTrigger;

  bool get hasPendingChaosEvent => _chaosModeService.hasPendingChaosEvent;

  void consumeChanceTimeTrigger() => _chance.pendingTrigger = false;

  bool get isAwaitingChanceTime =>
      _chance.webEvent != null || (_chance.completer != null && !_chance.completer!.isCompleted);

  bool requestManualChanceTime({String? memberId}) {
    if (_chance.webEvent != null) return false;
    final inGroup = _s.session.activeGroup != null;
    GroupMemberRealism? bag;
    String name;
    if (inGroup) {
      if (memberId == null) _chance.previewUpcomingSpeaker();
      final card = memberId == null ? nextCharacter : _groupCardFor(memberId);
      if (card == null) return false;
      final id = memberId ?? _s.session.characterIdFor(card);
      bag = _s.graph.groups.members[id];
      if (!_chaosModeService.memberEnabled(bag)) return false;
      if (_chaosModeService.memberPending(bag) != null) return false;
      name = card.name;
    } else {
      if (!_chaosModeService.chaosModeEnabled) return false;
      if (_chaosModeService.hasPendingChaosEvent) return false;
      name = chanceTimeSpeakerName;
    }
    final wheel = _chance.spinWheelEvents(forName: inGroup ? name : null, memberBag: bag);
    if (wheel.isEmpty) return false;
    _chance.webEvent = wheel.first;
    _chance.webName = name;
    notifyListeners();
    return true;
  }

  CharacterCard? _groupCardFor(String memberId) {
    for (final c in _s.session.groupCharacters) {
      if (_s.session.characterIdFor(c) == memberId) return c;
    }
    return null;
  }

  String get chanceTimeSpeakerName => nextCharacter?.name ?? activeCharacter?.name ?? 'Character';

  String? get webChanceTimeDisplay => _chance.webEvent == null
      ? null
      : _chance.resolveChanceTimeEvent(_chance.webEvent!, _chance.webName ?? chanceTimeSpeakerName);

  Future<void> acceptPendingChanceTime() async {
    final raw = _chance.webEvent;
    if (raw == null) return;
    await _chance.applyChanceTimeResult(raw, _chance.webName ?? chanceTimeSpeakerName);
  }
}

class RecapControls {
  RecapControls(this._s);

  final SendSpine _s;

  SessionStore get _sessions => _s.sessions;

  void setSummary(String text) {
    _sessions.rememberRecapEdit(text);
    final id = _s.session.currentSessionId;
    if (id != null) {
      unawaited(_s.graph.journalStore.persistRecap(id, text));
    }
    _s.saveChat();
    _s.notify();
  }

  void setSummaryPaused(bool paused) {
    _sessions.summaryPaused = paused;
    _s.notify();
  }

  Future<void> forceSummaryUpdate() async {
    if (_sessions.isSummaryGenerating) return;
    await _sessions.window.awaitHistoryHydrated();
    await _s.graph.journalMaintenance.runMaintenancePass(force: true);
  }
}
