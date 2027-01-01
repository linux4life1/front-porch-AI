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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_deps.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';

class AwayPulseRunner {
  AwayPulseRunner(this._d);

  final CastDeps _d;

  final AwayPulseState state = AwayPulseState();

  ChatSessionState get _session => _d.session;
  CastShellHooks get _h => _d.hooks;
  TurnEngine get _turn => _d.turn();
  RealismScope get _scope => _d.realism();
  TimeService get _timeService => _scope.time();
  GroupRealismStore get _groupStore => _scope.groups;
  Map<String, GroupMemberRealism> get _groupRealism => _groupStore.members;
  GroupChat? get _activeGroup => _session.activeGroup;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;

  Future<void> runAwayPulse({required String userText, required bool fromUserSend}) async {
    if (_activeGroup == null) return;
    bool realismFor(CharacterCard c) => _scope.realismEnabledFor?.call(_d.characterIdFor(c)) ?? _scope.realismEnabled();
    if (!_groupCharacters.any(realismFor)) return;
    if (fromUserSend) {
      state.beginUserSend(userText);
    } else if (state.lastUserText.isEmpty) {
      state.lastUserText = userText;
    }
    if (!AwayPulse.shouldPulse(
      fromUserSend: fromUserSend,
      presentSpeakerTurns: state.presentSpeakerTurns,
      nobodyPresent: _groupCharacters.every(_d.send().speakers.groupSpeakerSkips),
    )) {
      return;
    }

    PresenceWhere presenceOf(CharacterCard card) {
      final work = _d.send().speakers.workFieldsFor(card);
      return derivePresence(
        occupation: work.occupation,
        hours: work.hours,
        clockMinutes: _timeService.clockMinutes,
        weekday: _timeService.clock.weekday,
        workDays: work.workDays,
        heldAway: _groupRealism[_d.characterIdFor(card)]?.awayHeld ?? false,
        inScene: _d.send().speakers.memberInScene(card),
      );
    }

    final text = userText.trim().isEmpty ? state.lastUserText : userText;
    final addressed = fromUserSend ? AwayPulse.addressedAwayMember(roster: _groupCharacters, userText: text, presenceOf: presenceOf) : null;
    final targets = AwayPulse.quietPulseTargets(
      roster: _groupCharacters,
      userText: text,
      presenceOf: presenceOf,
      isHeld: (c) => _groupRealism[_d.characterIdFor(c)]?.awayHeld ?? false,
    ).where(realismFor).toList();
    final userName = _d.personas.persona.name.trim();
    final exchange = recentExchange(_session.messages);
    final eval = _d.judges().makeWithUserEval();
    final flipped = <({String id, int lastSpokeIndex})>[];

    for (final card in targets) {
      final id = _d.characterIdFor(card);
      final verdict = await eval.detectQuiet(
        charName: card.name,
        userName: userName.isEmpty ? 'the user' : userName,
        recentExchange: exchange,
        stance: _groupRealism[id]?.spatialStance ?? '',
        directing: _h.directing(),
        // The quiet flag (with inGroup) picks the pulse rubric: a shown
        // return, never the speaker glance's silent-scene default.
        inGroup: true,
      );
      debugPrint('[Presence] away-pulse ${card.name}=$verdict');
      if (verdict == true) {
        flipped.add((id: id, lastSpokeIndex: _lastSpokeIndex(card.name)));
      }
    }

    final pick = AwayPulse.pickReturnSpeak(
      addressedAwayId: addressed == null ? null : _d.characterIdFor(addressed),
      flippedTrueOldestFirst: AwayPulse.orderOldestAway(flipped),
      alreadyUsedThisSend: fromUserSend && state.returnSpeakUsedThisUserSend,
    );
    final forcedPresent = _session.groupManager?.hasForcedSpeaker ?? false;
    if (pick != null && !forcedPresent) {
      state.pendingReturnSpeakId = pick;
      state.pendingReturnForcedByAt = addressed != null && pick == _d.characterIdFor(addressed);
      if (fromUserSend) state.returnSpeakUsedThisUserSend = true;
    }
  }

  Future<void> pulseBeforeBareAddress(CharacterCard card, String typed) async {
    await runAwayPulse(userText: typed, fromUserSend: true);
    if (state.pendingReturnSpeakId == _d.characterIdFor(card)) {
      state.consumingReturnSpeak = true;
    }
  }

  PresenceWhere? groupMemberPresence(String memberId) {
    if (_activeGroup == null) return null;
    for (final card in _groupCharacters) {
      if (_d.characterIdFor(card) != memberId) continue;
      final work = _d.send().speakers.workFieldsFor(card);
      return derivePresence(
        occupation: work.occupation,
        hours: work.hours,
        clockMinutes: _timeService.clockMinutes,
        weekday: _timeService.clock.weekday,
        workDays: work.workDays,
        heldAway: _groupRealism[memberId]?.awayHeld ?? false,
        inScene: _d.send().speakers.memberInScene(card),
      );
    }
    return null;
  }

  Future<bool> setGroupMemberAway(String memberId, {required bool away}) async {
    if (_activeGroup == null || _turn.isTurnBusy) return false;
    if (!_groupCharacters.any((c) => _d.characterIdFor(c) == memberId)) {
      return false;
    }
    final slot = _groupStore.memberForWrite(memberId);
    if (!away) slot.awayCare = slot.awayCare.interrupt(_timeService.clock);
    slot.awayHeld = away;
    slot.withUser = !away;
    if (!away && state.pendingReturnSpeakId == memberId) {
      state.pendingReturnSpeakId = null;
    }
    debugPrint('[Presence] manual ${away ? 'away' : 'back'} $memberId');
    await _d.saveChat();
    _d.notify();
    return true;
  }

  void releaseHeldAway(CharacterCard card) {
    final id = _d.characterIdFor(card);
    if (!(_groupRealism[id]?.awayHeld ?? false)) return;
    final slot = _groupStore.memberForWrite(id);
    slot.awayCare = slot.awayCare.interrupt(_timeService.clock);
    slot.awayHeld = false;
    slot.withUser = true;
    debugPrint('[Presence] addressed back $id');
  }

  int _lastSpokeIndex(String name) {
    var last = -1;
    for (var i = 0; i < _session.messages.length; i++) {
      final m = _session.messages[i];
      if (!m.isUser && !m.isPrivateCutaway && m.sender == name) last = i;
    }
    return last;
  }
}
