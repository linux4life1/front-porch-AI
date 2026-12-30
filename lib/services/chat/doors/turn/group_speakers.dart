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
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';

import '../../away_self_care.dart';
import 'cutaway_turn.dart';
import 'send_spine.dart';

class GroupSpeakers {
  GroupSpeakers(this._s);

  final SendSpine _s;

  ChatSessionState get _session => _s.session;
  TurnEngine get turnEngine => _s.engine;
  GroupChat? get _activeGroup => _session.activeGroup;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;
  AwayPulseState get _awayPulse => _s.cast.away.state;
  TimeService get _timeService => _s.graph.time;
  Map<String, GroupMemberRealism> get _groupRealism => _s.graph.groups.members;
  bool get _isTurnBusy => turnEngine.isTurnBusy;
  bool isScenarioFacilitator(CharacterCard card) =>
      _s.deps.doors.sessions().scenarioFor(card) != null;
  String _getCharacterIdFromCard(CharacterCard card) => _s.characterIdFor(card);
  void notifyListeners() => _s.notify();

  bool _scenarioUnavailable(CharacterCard? card) =>
      card != null &&
      (_session.groupManager?.observerMode ?? false) &&
      isScenarioFacilitator(card);

  bool canQueueSpeaker(CharacterCard card) => !_scenarioUnavailable(card);

  bool rejectUnavailableScenarioSpeaker(CharacterCard card) {
    if (canQueueSpeaker(card)) return false;
    _s.cast.guests.setStatus(
      'Switch to Player mode to address a Scenario facilitator.',
      isError: true,
    );
    return true;
  }

  bool wasSpeakerExplicitlyPicked(CharacterCard? forced) {
    discardUnavailableScenarioHold();
    return forced != null || queuedSpeaker != null;
  }

  /// A stage entrance or exit uses Character dialogue in either group mode.
  void discardUnavailableScenarioHold({bool stageBeat = false}) {
    final manager = _session.groupManager;
    final held = queuedSpeaker;
    if (manager == null ||
        held == null ||
        (!stageBeat && !manager.observerMode) ||
        !isScenarioFacilitator(held)) {
      return;
    }
    manager.clearQueuedSpeaker();
    manager.clearForcedSpeaker();
  }

  Future<void> triggerNextCharacter() async {
    if (_activeGroup == null || _groupCharacters.isEmpty || _isTurnBusy) {
      return;
    }
    await turnEngine.generate(GenerationMode.normal, scheduledGroupTurn: true);
  }

  void setNextCharacter(CharacterCard character) {
    if (rejectUnavailableScenarioSpeaker(character)) return;
    _session.groupManager?.setNextSpeaker(character);
    notifyListeners(); // ensure UI updates even if manager didn't notify

    if (_activeGroup != null) {
      _s.objectives.loadObjectivesForCurrentSpeaker();
    }
  }

  void queueSpeaker(CharacterCard character) {
    if (_activeGroup != null) {
      if (rejectUnavailableScenarioSpeaker(character)) return;
      if (!_s.storage.memorySettings.groupPresenceContextEnabled) _s.cast.away.releaseHeldAway(character);
      _session.groupManager?.queueSpeaker(character);
    } else if (character.dbId != null && character.dbId == _session.activeCharacter?.dbId) {
      _s.cast.guests.clearNextQueuedGuest();
    } else {
      _s.cast.guests.queueNextGuest(character);
    }
    notifyListeners();
  }

  CharacterCard? get queuedSpeaker {
    final manager = _session.groupManager;
    if (_activeGroup != null && manager != null) {
      if (!manager.hasQueuedSpeaker && !manager.hasForcedSpeaker) return null;
      return manager.nextSpeaker;
    }
    return _s.cast.guests.nextQueuedGuest;
  }

  void clearQueuedSpeaker() {
    _session.groupManager?.clearQueuedSpeaker();
    _session.groupManager?.clearForcedSpeaker();
    _s.cast.guests.clearNextQueuedGuest();
    notifyListeners();
  }

  CharacterCard _pickNextGroupCharacter() {
    if (_session.groupManager == null) {
      throw StateError('No active group');
    }
    return _session.groupManager!.pickNextSpeaker();
  }

  bool groupSpeakerSkips(CharacterCard card, {DateTime? at}) {
    if (_activeGroup == null) return false;
    final work = workFieldsFor(card);
    final where = derivePresence(
      occupation: work.occupation,
      hours: work.hours,
      clockMinutes: at == null ? _timeService.clockMinutes : at.hour * 60 + at.minute,
      weekday: (at ?? _timeService.clock).weekday,
      workDays: work.workDays,
      heldAway: _groupRealism[_getCharacterIdFromCard(card)]?.awayHeld ?? false,
      inScene: memberInScene(card),
    );
    return groupTurnSkips(where);
  }

  AwayBeat? scheduledBeat(CharacterCard card) {
    if (!_s.storage.memorySettings.groupPresenceContextEnabled || isScenarioFacilitator(card)) return null;
    final id = _getCharacterIdFromCard(card);
    final where = _s.cast.away.groupMemberPresence(id);
    if (where == null || !groupTurnSkips(where)) return null;
    final care = _groupRealism[id]?.awayCare ?? const AwayCare();
    final beat = AwayBeat.capture(where, care, _timeService.clock, workFieldsFor(card).hours);
    return beat.due(_session.messages, id) ? beat : null;
  }

  bool get hasPresent => _groupCharacters.any((c) => !isScenarioFacilitator(c) && !groupSpeakerSkips(c));

  bool _offer(CharacterCard card) =>
      scheduledBeat(card) != null && (_session.messages.isEmpty || !_session.messages.last.isPrivateCutaway || !hasPresent);

  CharacterCard pickPresentGroupSpeaker({bool scheduled = false}) {
    discardUnavailableScenarioHold();
    final forced = (_session.groupManager?.hasForcedSpeaker ?? false) || (_session.groupManager?.hasQueuedSpeaker ?? false);
    if (forced) {
      return _pickNextGroupCharacter();
    }
    final returnId = _awayPulse.pendingReturnSpeakId;
    if (returnId != null) {
      for (final card in _groupCharacters) {
        if (!isScenarioFacilitator(card) &&
            _getCharacterIdFromCard(card) == returnId) {
          _awayPulse.consumingReturnSpeak = true;
          _session.groupManager?.advanceAfterRegeneration(card);
          return card;
        }
      }
    }
    final first = _pickNextGroupCharacter();
    var present = _presentFrom(first, scheduled: scheduled);
    if (present == null && isScenarioFacilitator(first)) {
      present = _groupCharacters
          .where((card) => !isScenarioFacilitator(card))
          .firstOrNull;
    }
    if (present == null || identical(present, first)) return first;
    _session.groupManager?.advanceAfterRegeneration(present);
    return present;
  }

  CharacterCard? get upcomingGroupSpeaker => _preview(scheduled: false);
  CharacterCard? get nextScheduledSpeaker => _preview(scheduled: true);

  CharacterCard? _preview({required bool scheduled}) {
    final manager = _session.groupManager;
    if (manager == null || !manager.isActive) return null;
    final head = manager.nextSpeaker;
    if ((manager.hasForcedSpeaker || manager.hasQueuedSpeaker) &&
        !_scenarioUnavailable(head)) {
      return head;
    }
    final returnId = _awayPulse.pendingReturnSpeakId;
    if (returnId != null) {
      for (final card in _groupCharacters) {
        if (!isScenarioFacilitator(card) &&
            _getCharacterIdFromCard(card) == returnId) {
          return card;
        }
      }
    }
    if (head == null) return null;
    return _presentFrom(head, scheduled: scheduled) ??
        (isScenarioFacilitator(head) ? _groupCharacters.where((card) => !isScenarioFacilitator(card)).firstOrNull : head);
  }

  CharacterCard? _presentFrom(CharacterCard head, {bool scheduled = false}) {
    final cast = _groupCharacters;
    final start = cast.indexWhere((c) => identical(c, head));
    if (start < 0) {
      return isScenarioFacilitator(head) || groupSpeakerSkips(head) ? null : head;
    }
    for (var i = 0; i < cast.length; i++) {
      final card = cast[(start + i) % cast.length];
      if (!isScenarioFacilitator(card) && (!groupSpeakerSkips(card) || (scheduled && _offer(card)))) return card;
    }
    return null;
  }

  String presenceSkipBanner(CharacterCard card) {
    final work = workFieldsFor(card);
    final where = derivePresence(
      occupation: work.occupation,
      hours: work.hours,
      clockMinutes: _timeService.clockMinutes,
      weekday: _timeService.clock.weekday,
      workDays: work.workDays,
      heldAway: _groupRealism[_getCharacterIdFromCard(card)]?.awayHeld ?? false,
      inScene: memberInScene(card),
    );
    if (where == PresenceWhere.atWork) {
      final range = parseWorkHoursRange(work.hours);
      final until = range == null ? '' : ' until ${StoryClock.formatClock(DateTime.utc(2000, 1, 1, range.$2 ~/ 60, range.$2 % 60))}';
      final job = work.occupation.trim();
      return '${card.name} is at work${job.isEmpty ? '' : ' as a $job'}$until.';
    }
    return '${card.name} is away.';
  }

  WorkFields workFieldsFor(CharacterCard card) => workFieldsForMember(card, _s.deps.services.characters()?.characters ?? const <CharacterCard>[]);

  bool memberInScene(CharacterCard card) {
    if (_activeGroup == null) return true;
    final id = _getCharacterIdFromCard(card);
    final judged = _groupRealism[id]?.withUser;
    if (judged != null) return judged;
    var seen = 0;
    for (final m in _session.messages.reversed) {
      if (m.isUser || m.isPrivateCutaway) continue;
      if (m.sender == card.name) return true;
      if (++seen >= 8) break;
    }
    final stance = _groupRealism[id]?.spatialStance ?? '';
    return !stanceSaysAway(stance);
  }
}
