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

import 'package:front_porch_ai/services/chat_service.dart';

extension ChatServiceControls on ChatService {
  Future<void> setRealismEnabled(bool enabled) => controlsDoor.setRealismEnabled(enabled);

  Future<void> setObjectivesEnabled(bool enabled) => controlsDoor.setObjectivesEnabled(enabled);

  Future<void> setChaosModeEnabled(bool enabled) => controlsDoor.setChaosModeEnabled(enabled);

  Future<void> setChaosNsfwEnabled(bool enabled) => controlsDoor.setChaosNsfwEnabled(enabled);

  bool chaosSwitchFor(String memberId) => controlsDoor.chaosMembers.switchFor(memberId);

  bool chaosNsfwFor(String memberId) => controlsDoor.chaosMembers.nsfwFor(memberId);

  int chaosPressureFor(String memberId) => controlsDoor.chaosMembers.pressureFor(memberId);

  int chaosCooldownFor(String memberId) => controlsDoor.chaosMembers.cooldownFor(memberId);

  bool chaosHasPendingFor(String memberId) => controlsDoor.chaosMembers.hasPendingFor(memberId);

  String? chaosPendingFor(String memberId) => controlsDoor.chaosMembers.pendingFor(memberId);

  bool chaosSpicyFor(String memberId) => controlsDoor.chaosMembers.spicyFor(memberId);

  List<({String memberId, String name, bool enabled})> chaosCastDigest() => controlsDoor.chaosMembers.castDigest();

  Future<void> setMemberChaosEnabled(String memberId, bool on) => controlsDoor.chaosMembers.setSwitch(memberId, on);

  Future<void> setMemberChaosNsfw(String memberId, bool on) => controlsDoor.chaosMembers.setNsfw(memberId, on);

  bool get enjoysLowHygiene => controlsDoor.enjoysLowHygiene;

  void refreshEnjoysLowHygieneFromActiveCharacter() => controlsDoor.refreshEnjoysLowHygieneFromActiveCharacter();

  Future<void> persistGroupMemberExtensions({String? memberId}) =>
      controlsDoor.persistGroupMemberExtensions(memberId: memberId);

  bool realismSwitchFor(String memberId) => isGroupMode ? realism.groups.realismOnFor(memberId) : realismChatSwitch;

  bool needsSwitchFor(String memberId) => isGroupMode ? realism.groups.needsOnFor(memberId) : needsSimEnabled;

  bool afterglowSwitchFor(String memberId) =>
      isGroupMode ? realism.groups.afterglowOnFor(memberId) : afterglowChatSwitch;

  bool bbSwitchFor(String memberId) => isGroupMode ? realism.groups.bbOnFor(memberId) : bbChatSwitch;

  Future<void> setMemberBbEnabled(String memberId, bool on) =>
      isGroupMode ? controlsDoor.memberSwitches.setBb(memberId, on) : controlsDoor.setBbEnabled(on);

  Future<void> setBbEnabled(bool on) => controlsDoor.setBbEnabled(on);

  Future<void> setMemberRealismEnabled(String memberId, bool on) =>
      isGroupMode ? controlsDoor.memberSwitches.setRealism(memberId, on) : setRealismEnabled(on);

  Future<void> setMemberNeedsEnabled(String memberId, bool on) =>
      isGroupMode ? controlsDoor.memberSwitches.setNeeds(memberId, on) : setNeedsSimEnabled(on);

  Future<void> setMemberAfterglowSwitch(String memberId, bool on) =>
      isGroupMode ? controlsDoor.memberSwitches.setAfterglow(memberId, on) : setAfterglowEnabled(on);

  bool realismEnabledFor(String memberId) => isGroupMode ? controlsDoor.realismEnabledFor(memberId) : realismEnabled;

  bool needsActiveFor(String memberId) => isGroupMode ? realism.needsPass.activeFor(memberId) : needsActive;

  Future<void> nudgeTimePeriod(int delta) => controlsDoor.clock.nudgeTimePeriod(delta);

  Future<void> setStoryClock(DateTime clock) => controlsDoor.clock.setStoryClock(clock);

  Future<void> setStoryStartDate(DateTime date) => controlsDoor.clock.setStoryStartDate(date);

  List<String> spinWheelEvents({String? forName}) => controlsDoor.chance.spinWheelEvents(
    forName: forName,
    memberBag: forName == null ? null : controlsDoor.chance.bagForName(forName),
  );

  String resolveChanceTimeEvent(String raw, String charName) =>
      controlsDoor.chance.resolveChanceTimeEvent(raw, charName);

  Future<void> applyChanceTimeResult(String event, String charName) =>
      controlsDoor.chance.applyChanceTimeResult(event, charName);

  bool checkAndTickChaosPressure() => controlsDoor.chance.checkAndTickChaosPressure();
}
