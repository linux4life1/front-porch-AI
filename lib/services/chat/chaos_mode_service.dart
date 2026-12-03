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

import 'dart:math';

import 'package:flutter/foundation.dart';

import 'chaos/chaos.dart';
import 'group_member_realism.dart';
import 'pressure_roll.dart';

class ChaosModeService {
  final VoidCallback onNotify;
  final Future<void> Function() onSaveChat;
  final void Function(String key, String value) onSetPendingRealismMetadata;

  final bool Function()? isAdultAllowed;

  final ChaosFrequency Function()? getFrequency;

  final bool Function()? isHardLockActive;

  bool _chaosModeEnabled = false;
  bool _chaosNsfwEnabled = false; // the chat's spicy switch
  int _chaosPressure = 0; // 0–100; grows each turn without a trigger
  int _cooldownTurns = 0; // user turns left with no growth and no roll
  String? _pendingChaosInjection; // event text to inject into the next response prompt
  bool _chaosEventDelivered = false; // true after the event has been used in at least one generation
  final List<String> _recentEvents = []; // raw texts, newest last

  final Random _random;

  ChaosModeService({
    required this.onNotify,
    required this.onSaveChat,
    required this.onSetPendingRealismMetadata,
    this.isAdultAllowed,
    this.getFrequency,
    this.isHardLockActive,
    Random? random,
  }) : _random = random ?? Random();

  bool get chaosModeEnabled => _chaosModeEnabled;
  bool get chaosNsfwEnabled => _chaosNsfwEnabled;
  int get chaosPressure => _chaosPressure;
  int get cooldownTurns => _cooldownTurns;

  bool get adultAllowed => isAdultAllowed?.call() ?? false;

  bool get spicyActive => _chaosNsfwEnabled && adultAllowed;

  ChaosFrequency get frequency => getFrequency?.call() ?? ChaosFrequency.normal;

  bool get hasPendingChaosEvent => _pendingChaosInjection != null && !_chaosEventDelivered;

  String? get pendingChaosInjection => _pendingChaosInjection;
  bool get chaosEventDelivered => _chaosEventDelivered;

  static const int baseChance = 5;
  static const int growthPerTurn = 5;
  static const int pressureCap = 100;

  static const int recentMemory = 24;

  static final List<String> chanceTimeEventPool = [
    for (final e in kAllChaosEvents)
      if (!e.adult) e.text,
  ];

  static final List<String> chanceTimeNsfwPool = [
    for (final e in kAllChaosEvents)
      if (e.adult) e.text,
  ];

  static ChaosCategory categoryOf(String rawEvent) => chaosEventFor(rawEvent)?.category ?? ChaosCategory.wildCard;

  void setModeEnabled(bool enabled) {
    _chaosModeEnabled = enabled;
    if (!enabled) {
      _chaosPressure = 0;
      _cooldownTurns = 0;
    }
  }

  void setNsfwEnabled(bool enabled) {
    _chaosNsfwEnabled = enabled;
  }

  void setPressure(int value) {
    _chaosPressure = value;
  }

  void setPendingChaosInjection(String? value) {
    _pendingChaosInjection = value;
  }

  void setEventDelivered(bool value) {
    _chaosEventDelivered = value;
  }

  void resetForFreshChat() {
    _chaosModeEnabled = false;
    _chaosNsfwEnabled = false;
    _chaosPressure = 0;
    _cooldownTurns = 0;
    _pendingChaosInjection = null;
    _chaosEventDelivered = false;
    _recentEvents.clear();
  }

  void seedFromGroupOrExt(bool modeEnabled, bool nsfwEnabled) {
    _chaosModeEnabled = modeEnabled;
    _chaosNsfwEnabled = nsfwEnabled;
  }

  void loadScalars({required bool modeEnabled, required int pressure, bool? nsfwEnabled}) {
    _chaosModeEnabled = modeEnabled;
    _chaosPressure = pressure;
    _cooldownTurns = 0;
    if (nsfwEnabled != null) _chaosNsfwEnabled = nsfwEnabled;
  }

  void clearDeliveredPendingIfAny() {
    if (_chaosEventDelivered) {
      _pendingChaosInjection = null;
      _chaosEventDelivered = false;
    }
  }

  List<String> spinWheelEvents({
    bool allowPair = false,
    bool allowUser = true,
    GroupMemberRealism? memberBag,
    bool? hardLockOverride,
  }) {
    return buildChaosWheel(
      includeAdult: memberBag == null ? spicyActive : memberSpicyActive(memberBag),
      allowPair: allowPair,
      allowUser: allowUser,
      hardLockActive: hardLockOverride ?? (isHardLockActive?.call() ?? false),
      recent: _recentEvents,
      random: _random,
    );
  }

  void rememberEvent(String rawEvent) {
    _recentEvents
      ..remove(rawEvent)
      ..add(rawEvent);
    if (_recentEvents.length > recentMemory) _recentEvents.removeAt(0);
  }

  Future<void> applyPreparedEvent(String display) async {
    _pendingChaosInjection = display;
    _chaosPressure = 0;
    _cooldownTurns = frequency.cooldown;

    onSetPendingRealismMetadata('chance_time_event', display);

    await onSaveChat();
    onNotify();
    debugPrint('[ChanceTime] Applied: $display — injecting into next response');
  }

  bool checkAndTickChaosPressure() {
    if (!_chaosModeEnabled) return false;
    final f = frequency;
    final tick = PressureRoll.tick(
      base: f.base,
      growthMin: f.growth,
      growthMax: f.growth,
      pressureCap: pressureCap,
      chanceCap: pressureCap,
      pressure: _chaosPressure,
      cooldown: _cooldownTurns,
      random: _random,
    );
    _chaosPressure = tick.pressure;
    _cooldownTurns = tick.cooldown;
    if (tick.fired) {
      debugPrint('[ChanceTime] Auto-trigger! pressure=$_chaosPressure% roll=${tick.roll}');
    }
    return tick.fired;
  }

  void markEventDelivered() {
    _chaosEventDelivered = true;
  }

  bool memberEnabled(GroupMemberRealism? bag) => bag?.chaosSwitch ?? false;
  bool memberNsfw(GroupMemberRealism? bag) => bag?.chaosNsfw ?? false;
  int memberPressure(GroupMemberRealism? bag) => bag?.chaosPressure ?? 0;
  int memberCooldown(GroupMemberRealism? bag) => bag?.chaosCooldown ?? 0;
  String? memberPending(GroupMemberRealism? bag) => bag?.chaosPendingEvent;

  bool memberHasPending(GroupMemberRealism? bag) =>
      bag?.chaosPendingEvent != null && !(bag?.chaosEventDelivered ?? false);

  bool memberSpicyActive(GroupMemberRealism? bag) => memberNsfw(bag) && adultAllowed;

  bool checkAndTickMember(GroupMemberRealism bag) {
    if (!memberEnabled(bag)) return false;
    final f = frequency;
    final tick = PressureRoll.tick(
      base: f.base,
      growthMin: f.growth,
      growthMax: f.growth,
      pressureCap: pressureCap,
      chanceCap: pressureCap,
      pressure: bag.chaosPressure,
      cooldown: bag.chaosCooldown,
      random: _random,
    );
    bag.chaosPressure = tick.pressure;
    bag.chaosCooldown = tick.cooldown;
    if (tick.fired) {
      debugPrint('[ChanceTime] Auto-trigger (${bag.chaosPressure}%) roll=${tick.roll}');
    }
    return tick.fired;
  }

  Future<void> applyPreparedEventMember(GroupMemberRealism bag, String display) async {
    bag.chaosPendingEvent = display;
    bag.chaosEventDelivered = false;
    bag.chaosPressure = 0;
    bag.chaosCooldown = frequency.cooldown;

    onSetPendingRealismMetadata('chance_time_event', display);

    await onSaveChat();
    onNotify();
    debugPrint('[ChanceTime] Applied for member: $display');
  }

  void markEventDeliveredMember(GroupMemberRealism bag) {
    bag.chaosEventDelivered = true;
  }

  void clearDeliveredPendingMemberIfAny(GroupMemberRealism bag) {
    if (bag.chaosEventDelivered) {
      bag.chaosPendingEvent = null;
      bag.chaosEventDelivered = false;
    }
  }

  void resetMember(GroupMemberRealism bag) {
    bag.chaosPendingEvent = null;
    bag.chaosEventDelivered = false;
    bag.chaosPressure = 0;
    bag.chaosCooldown = 0;
  }
}
