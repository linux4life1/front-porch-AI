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
import 'package:front_porch_ai/services/chat/doors/controls/controls_deps.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';

class ChanceTime {
  ChanceTime(this._d);

  final ControlsDeps _d;

  RealismGraph get _g => _d.graph();
  ChatSessionState get _session => _d.session;
  GroupChat? get _activeGroup => _session.activeGroup;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;

  CharacterCard? get _upcomingSpeaker => _d.send().speakers.upcomingGroupSpeaker;

  String get _speakerName => _d.send().chanceReveal.chanceTimeSpeakerName;

  bool pendingTrigger = false;

  ({bool mayRoll, GroupMemberRealism? bag})? chaosGateForTurn() {
    if (_activeGroup == null) {
      final chaos = _g.chaos;
      if (!chaos.chaosModeEnabled || chaos.pendingChaosInjection != null) {
        return null;
      }
      return (mayRoll: true, bag: null);
    }
    final chaos = _g.chaos;
    if (!_g.groups.members.values.any((b) => b.chaosSwitch == true)) {
      return null;
    }
    _previewSpeaker();
    final card = _upcomingSpeaker;
    if (card == null) return null;
    final id = _session.characterIdFor(card);
    if (id.isEmpty) return null;
    final bag = _g.groups.members[id];
    if (!chaos.memberEnabled(bag) || chaos.memberPending(bag) != null) {
      return null;
    }
    return (mayRoll: true, bag: bag);
  }

  String? bogeyOwnerId() {
    if (_activeGroup == null) {
      final c = _session.activeCharacter;
      return c == null ? null : _session.characterIdFor(c);
    }
    _previewSpeaker();
    final card = _upcomingSpeaker;
    return card == null ? null : _session.characterIdFor(card);
  }

  void clearDeliveredPendingsAllOwners() {
    _g.chaos.clearDeliveredPendingIfAny();
    if (_activeGroup == null) return;
    for (final bag in _g.groups.members.values) {
      _g.chaos.clearDeliveredPendingMemberIfAny(bag);
    }
  }

  Completer<void>? completer;

  String? webEvent;

  String? webName;

  List<String> spinWheelEvents({String? forName, GroupMemberRealism? memberBag}) {
    if (forName == null) _previewSpeaker();
    final name = forName ?? _speakerName;
    return _g.chaos.spinWheelEvents(
      allowPair: _partners(name).isNotEmpty,
      allowUser: !(_session.groupManager?.observerMode ?? false),
      memberBag: memberBag,
      hardLockOverride: forName == null ? null : hardLockForSpeakerNamed(forName),
    );
  }

  void _previewSpeaker() {
    if (_activeGroup == null || _upcomingSpeaker != null) return;
    _session.groupManager?.previewRandomSpeaker();
  }

  void previewUpcomingSpeaker() => _previewSpeaker();

  void _holdSpeaker(String name) {
    if (_activeGroup == null || _upcomingSpeaker != null) return;
    final card = _groupCharacters.where((c) => c.name == name).firstOrNull;
    if (card != null) _session.groupManager?.previewSpeaker(card);
  }

  bool hardLockForSpeakerNamed(String name) {
    if (_activeGroup == null) {
      if (!_g.nsfw.nsfwCooldownEnabled) return false;
      final r = _g.nsfw.refractory;
      return r.running && !r.soft;
    }
    final card = _groupCharacters.where((c) => c.name == name).firstOrNull;
    if (card == null) return false;
    final id = _session.characterIdFor(card);
    if (!_d.storage.realismSettings.afterglowEnabled || !_g.groups.afterglowOnFor(id)) {
      return false;
    }
    final r = _g.groups.members[id]?.refractory ?? Refractory.none;
    return r.running && !r.soft;
  }

  bool get speakerHardLocked => hardLockForSpeakerNamed(_speakerName);

  List<String> _partners(String speakerName) => [
    for (final c in _groupCharacters)
      if (c.name != speakerName) c.name,
  ];

  String resolveChanceTimeEvent(String raw, String charName) {
    var text = raw.replaceAll('{{char}}', charName);
    if (text.contains('{{user}}')) {
      final user = _d.personas.persona.name.trim();
      text = text.replaceAll('{{user}}', user.isEmpty ? 'you' : user);
    }
    if (text.contains('{{other}}')) {
      final partners = _partners(charName);
      final other = partners.isEmpty ? 'someone nearby' : partners[raw.hashCode.abs() % partners.length];
      text = text.replaceAll('{{other}}', other);
    }
    return text;
  }

  GroupMemberRealism? bagForName(String name) {
    if (_activeGroup == null) return null;
    final card = _groupCharacters.where((c) => c.name == name).firstOrNull;
    if (card == null) return null;
    return _g.groups.members[_session.characterIdFor(card)];
  }

  Future<void> applyChanceTimeResult(String event, String charName) async {
    final parked = completer;
    if (parked != null && parked.isCompleted) return;
    final bag = bagForName(charName);
    if (_activeGroup != null && bag == null) {
      webEvent = null;
      webName = null;
      if (parked != null && !parked.isCompleted) parked.complete();
      return;
    }
    _holdSpeaker(charName);
    var applied = event;
    if (chaosEventFor(event)?.desireAsserting == true && hardLockForSpeakerNamed(charName)) {
      final wheel = spinWheelEvents(forName: charName, memberBag: bag);
      applied = wheel.firstWhere((t) => chaosEventFor(t)?.desireAsserting != true, orElse: () => wheel.first);
    }
    final display = resolveChanceTimeEvent(applied, charName);
    _g.chaos.rememberEvent(applied);
    if (bag != null) {
      await _g.chaos.applyPreparedEventMember(bag, display);
    } else {
      await _g.chaos.applyPreparedEvent(display);
    }
    webEvent = null;
    webName = null;
    if (parked != null && !parked.isCompleted) parked.complete();
  }

  bool checkAndTickChaosPressure() => _g.chaos.checkAndTickChaosPressure();
}
