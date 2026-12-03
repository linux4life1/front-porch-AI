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

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/controls/bogey_rolls.dart';
import 'package:front_porch_ai/services/chat/doors/controls/chance_time.dart';
import 'package:front_porch_ai/services/chat/doors/controls/controls_deps.dart';
import 'package:front_porch_ai/services/chat/doors/controls/group_member_ext_writer.dart';
import 'package:front_porch_ai/services/chat/doors/controls/member_chaos.dart';
import 'package:front_porch_ai/services/chat/doors/controls/member_switches.dart';
import 'package:front_porch_ai/services/chat/doors/controls/story_clock_nudges.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/storage_service.dart';

export 'package:front_porch_ai/services/chat/doors/controls/chance_time.dart';
export 'package:front_porch_ai/services/chat/doors/controls/controls_deps.dart';
export 'package:front_porch_ai/services/chat/doors/controls/story_clock_nudges.dart';

class ControlsDoor {
  ControlsDoor(this.deps);

  final ControlsDeps deps;

  ChatSessionState get _session => deps.session;
  StorageService get _storage => deps.storage;
  RealismGraph get _g => deps.graph();
  GroupChat? get _activeGroup => _session.activeGroup;

  bool _realismChatSwitch = false;

  bool needsSimEnabled = false;

  bool objectivesEnabled = true;

  bool _pocketsChatSwitch = true;

  bool chatEnjoysLowHygiene = false;

  bool _callMode = false;

  bool get realismChatSwitch => _realismChatSwitch;

  bool get chatRealism => _realismChatSwitch;
  void setChatRealism(bool on) => _realismChatSwitch = on;

  bool get pocketsChatSwitch => _pocketsChatSwitch;
  void setChatPockets(bool on) => _pocketsChatSwitch = on;

  bool get realismEnabled =>
      permission.allowed &&
      (_activeGroup == null ? _realismChatSwitch : _g.groups.realismOnFor(_g.groups.currentSpeakerId()));

  bool realismEnabledFor(String? id) =>
      permission.allowed && (_activeGroup == null ? chatRealism : _g.groups.realismOnFor(id));

  bool bbEnabledFor(String? id) => memberSwitches.bbEnabledFor(id);
  bool get bbChatSwitch => memberSwitches.chatBbSwitch;
  void setChatBb(bool on) => memberSwitches.chatBbSwitch = on;

  bool get objectivesActive =>
      (_activeGroup == null ? objectivesEnabled : _g.groups.objectivesOnFor(_g.groups.currentSpeakerId())) &&
      _storage.realismSettings.objectivesEnabled;

  bool get clockRunning => StoryClock.isRunning(passageOfTimeEnabled: _storage.realismSettings.passageOfTimeDefault);

  bool get oneShotActive => resolveOneShotMode(
    mode: _storage.realismSettings.oneShotMode,
    isLocal: deps.lanes.evalModelIsLocal,
    toolSupport: _g.transport.probe.supportFor(_g.transport.backendIdentity),
    callMode: _callMode,
    preferTextEvals: _storage.realismSettings.preferTextEvals,
  );

  bool get callMode => _callMode;

  void setCallMode(bool value) {
    _callMode = value;
    if (!value) deps.send().exitCallModelSwap();
    deps.notify();
  }

  bool get enjoysLowHygiene {
    if (_activeGroup != null) {
      return _session.activeCharacter?.frontPorchExtensions?.enjoysLowHygiene ?? false;
    }
    return _session.activeCharacter?.frontPorchExtensions?.enjoysLowHygiene ?? chatEnjoysLowHygiene;
  }

  void refreshEnjoysLowHygieneFromActiveCharacter() {
    if (_session.activeCharacter != null) {
      chatEnjoysLowHygiene = _session.activeCharacter!.frontPorchExtensions?.enjoysLowHygiene ?? false;
      deps.notify();
    }
  }

  late final RealismPermissionWatch permission = RealismPermissionWatch(
    allowed: () => _storage.realismSettings.realismAllowed,
    turnBusy: () => realismTurnBusy,
    turn: deps.turn,
    onChange: _onRealismPermissionChanged,
    ready: _storage.initialized,
  );

  late final UserTurnHold userTurn = UserTurnHold(deps.notify);

  late final RealismStartQueue _realismStart = RealismStartQueue(
    busy: () => realismTurnBusy || deps.cast().baseline.isProcessingGreeting,
    turn: deps.turn,
    chatId: () => _session.currentSessionId,
    start: _startRealismNow,
  );

  bool get realismTurnBusy => deps.engine().isTurnBusy || userTurn.held;

  void _onRealismPermissionChanged(bool allowed) {
    if (deps.life.disposed) return;
    deps.notify();
    if (allowed) onRealismStarted();
  }

  void onRealismStarted() => _realismStart.request();

  void _startRealismNow() {
    if (!realismEnabled || _activeGroup != null || _session.activeCharacter == null) {
      return;
    }
    final baseline = deps.cast().baseline;
    if (baseline.greetingEvalPending && !_g.dance.hasBaseline) {
      debugPrint('[Realism] Consuming pending greeting eval (Realism started).');
      unawaited(baseline.runPostGreetingEval());
    } else if (!_g.dance.hasBaseline && _session.messages.length > 1) {
      debugPrint('[Realism] No baseline detected — running retroactive scan.');
      unawaited(baseline.runRetroactiveBaselineEval());
    }
  }

  late final MemberSwitches memberSwitches = MemberSwitches(deps);

  Future<void> setRealismEnabled(bool enabled) async {
    _realismChatSwitch = enabled;
    memberSwitches.applyToAll(realism: enabled);
    if (enabled) onRealismStarted();

    if (!enabled) {
      debugPrint(
        '[Realism] Disabled (preserving state: bond=${_g.relationship.affectionScore}, trust=${_g.relationship.trustLevel}, emotion=${_g.registers.emotion})',
      );
    }
    await deps.saveChat();
    deps.notify();
  }

  Future<void> setBbEnabled(bool on) => memberSwitches.setChatBb(on);

  Future<void> setPassageOfTimeEnabled(bool enabled) async {
    await _storage.realismSettings.setPassageOfTimeDefault(enabled);
    _g.time.markClockGateSource('porch_life');
    deps.notify();
  }

  Future<void> setNeedsSimEnabled(bool enabled) async {
    needsSimEnabled = enabled;
    memberSwitches.applyToAll(needs: enabled);
    final needs = _g.needs;
    if (enabled && needs.vector.isEmpty) {
      if (_activeGroup != null) {
        needs.initializeFreshWithDefaults(const {
          'hunger': 80,
          'bladder': 80,
          'energy': 80,
          'social': 80,
          'fun': 80,
          'hygiene': 80,
          'comfort': 80,
        });
      } else {
        final ext = _session.activeCharacter?.frontPorchExtensions;
        if (ext != null) {
          needs.initializeFreshWithDefaults(NeedsSimulation.baselinesFromExtensions(ext));
        } else {
          needs.initializeFresh();
        }
      }
    }
    deps.notify();
    await deps.saveChat();
  }

  Future<void> setObjectivesEnabled(bool enabled) async {
    objectivesEnabled = enabled;
    memberSwitches.applyToAll(objectives: enabled);
    await deps.saveChat();
    deps.notify();
  }

  Future<void> setPocketsEnabled(bool enabled) async {
    _pocketsChatSwitch = enabled;
    if (enabled && _g.hostPockets == null) {
      final card = _session.activeCharacter;
      if (card != null) {
        final seed = PocketsLedger.startingPocketsFor(card);
        if (!seed.isEmpty) _g.hostPockets = seed;
      }
    }
    deps.notify();
    await deps.saveChat();
  }

  Future<void> setMemberPocketsEnabled(String memberId, bool enabled) async {
    final bag = _g.groups.members[memberId];
    if (enabled && bag?.pockets == null) {
      for (final c in _session.groupCharacters) {
        if (deps.session.characterIdFor(c) == memberId) {
          final seed = PocketsLedger.startingPocketsFor(c);
          if (!seed.isEmpty) {
            _g.groups.memberForWrite(memberId).pockets = seed;
          }
          break;
        }
      }
    }
    _g.groups.memberForWrite(memberId).pocketsSwitch = enabled;
    deps.notify();
    await deps.saveChat();
  }

  bool pocketsSwitchFor(String memberId) {
    if (_activeGroup == null) return _pocketsChatSwitch;
    final seeded = _g.groups.members[memberId]?.pocketsSwitch;
    if (seeded != null) return seeded;
    for (final c in _session.groupCharacters) {
      if (deps.session.characterIdFor(c) == memberId) {
        return c.frontPorchExtensions?.pocketsEnabled ?? true;
      }
    }
    return true;
  }

  Future<void> setChaosModeEnabled(bool enabled) async {
    _g.chaos.setModeEnabled(enabled);
    await deps.saveChat();
    deps.notify();
  }

  Future<void> setChaosNsfwEnabled(bool enabled) async {
    _g.chaos.setNsfwEnabled(enabled);
    await deps.saveChat();
    deps.notify();
  }

  late final MemberChaos chaosMembers = MemberChaos(deps, memberSwitches);

  bool get afterglowChatSwitch => _activeGroup == null ? _g.nsfw.storedNsfwCooldownEnabled : _g.groups.afterglowOn;

  bool get afterglowSwitchForLoaded =>
      _activeGroup == null ? _g.nsfw.storedNsfwCooldownEnabled : _g.groups.afterglowOnFor(_g.nsfw.loadedMemberId);

  Future<void> setAfterglowEnabled(bool enabled) async {
    if (_activeGroup == null) {
      if (enabled == afterglowChatSwitch) return;
      _g.nsfw.setNsfwCooldownEnabled(enabled);
    } else {
      _g.groups.afterglowOn = enabled;
      memberSwitches.applyToAll(afterglow: enabled);
    }
    await deps.saveChat();
    deps.notify();
  }

  late final StoryClockNudges clock = StoryClockNudges(deps, clockRunning: () => clockRunning);

  late final ChanceTime chance = ChanceTime(deps);

  late final BogeyRolls bogeys = BogeyRolls(deps)
    ..globalEnabled = (() => _storage.memorySettings.bogeyRollsLive)
    ..bbEnabledFor = ((id) => bbEnabledFor(id))
    ..judgeRuns = (() => realismEnabled);

  Future<void> persistGroupMemberExtensions({String? memberId}) => _extWriter.persist(memberId: memberId);

  late final GroupMemberExtWriter _extWriter = GroupMemberExtWriter(deps);
}
