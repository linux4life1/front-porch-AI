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

import 'package:front_porch_ai/services/chat/heat_meter.dart';
import 'package:front_porch_ai/services/chat/refractory.dart';

class NsfwService {
  final int Function(String charId, String key) getGroupInt;
  final dynamic Function(String charId, String key) getGroupValue;
  final void Function(String charId, String key, dynamic value) setGroupValue;

  final bool Function() _isClockRunning;

  final bool Function()? _afterglowOn;

  final bool Function()? _chatSwitchOn;

  bool _carrying = false;

  bool _nsfwCooldownEnabled = false;

  String? _loadedMemberId;
  String? get loadedMemberId => _loadedMemberId;
  Refractory _refractory = Refractory.none;
  int _arousalLevel = 0; // -100 to +100 scale (tier-based, matching relationship system)
  int _heatLevel = 0; // 0 to 100: closeness to release (HeatMeter)

  NsfwService({
    required this.getGroupInt,
    required this.getGroupValue,
    required this.setGroupValue,
    bool Function()? isClockRunning,
    bool Function()? afterglowOn,
    bool Function()? chatSwitchOn,
    bool Function()? heatOn,
  }) : _isClockRunning = isClockRunning ?? _clockOn,
       _afterglowOn = afterglowOn,
       _chatSwitchOn = chatSwitchOn,
       _heatOn = heatOn;

  final bool Function()? _heatOn;
  bool get heatOn => _heatOn?.call() ?? true;

  static bool _clockOn() => true;

  bool get nsfwCooldownEnabled => _afterglowOn?.call() ?? _nsfwCooldownEnabled;

  bool get storedNsfwCooldownEnabled => _nsfwCooldownEnabled;

  bool get chatSwitchOn => _chatSwitchOn?.call() ?? true;
  int get arousalLevel => _arousalLevel;
  int get heatLevel => _heatLevel;

  Refractory get refractory => _refractory;
  int get refractoryMinutesRemaining => _refractory.minutes;
  int get refractoryMinutesTotal => _refractory.total;
  bool get refractoryOpened => _refractory.opened;
  bool get clockRunning => _isClockRunning();

  ({String chip, String prompt}) get refractoryWords => describeRefractory(
    _refractory.minutes,
    clockRunning: _isClockRunning(),
    soft: _refractory.soft,
    peaks: _refractory.peaksLastHour,
  );

  int get refractoryPeaksLastHour => _refractory.peaksLastHour;

  int get refractoryTailMinutes => _refractory.tail?.minutes ?? 0;

  bool get warmthTailActive => !_refractory.running && _refractory.peaksLastHour == 0 && refractoryTailMinutes > 0;

  bool get isOpeningAfterglowTurn => _refractory.isOpeningTurn;

  int get arousalTier => arousalTierForLevel(_arousalLevel);

  static int arousalTierForLevel(int level) {
    final raw = level ~/ 10; // integer division
    return raw > 10 ? 10 : (raw < -10 ? -10 : raw);
  }

  String get arousalTierName => arousalTierLabel(_arousalLevel);

  String arousalTierNameForLevel(int level) => arousalTierLabel(level);

  static String arousalTierLabel(int level) {
    final raw = level ~/ 10;
    final tier = raw > 10 ? 10 : (raw < -10 ? -10 : raw);
    if (tier >= 10) return 'Feverish';
    if (tier == 9) return 'Ecstatic';
    if (tier == 8) return 'Overwhelming';
    if (tier == 7) return 'Overcome';
    if (tier == 6) return 'Intense';
    if (tier == 5) return 'Aroused';
    if (tier == 4) return 'Stimulated';
    if (tier == 3) return 'Interested';
    if (tier == 2) return 'Aware';
    if (tier == 1) return 'Noticed';
    if (tier == 0) return 'Neutral';
    if (tier == -1) return 'Disinterested';
    if (tier == -2) return 'Apathetic';
    if (tier == -3) return 'Distant';
    if (tier == -4) return 'Cold';
    if (tier == -5) return 'Rejected';
    if (tier == -6) return 'Repelled';
    if (tier == -7) return 'Revolted';
    if (tier == -8) return 'Abhorrent';
    if (tier == -9) return 'Loathing';
    if (tier <= -10) return 'Deserted';
    return 'Unknown';
  }

  void setArousalLevel(int v) {
    _arousalLevel = v.clamp(-100, 100);
  }

  void setHeatLevel(int v) {
    _heatLevel = v.clamp(0, HeatMeter.maxHeat);
  }

  int applyHeatContact(HeatContact contact, {required int lustDelta}) {
    final before = _heatLevel;
    _heatLevel = HeatMeter.next(
      heat: _heatLevel,
      contact: contact,
      lust: _arousalLevel,
      lustDelta: lustDelta,
      hardLock: _refractory.running && !_refractory.soft,
    );
    return _heatLevel - before;
  }

  void setRefractory(Refractory r) {
    _refractory = r;
  }

  void applyClimaxEffects({
    required int turns,
    int? fixedMinutes,
    bool soft = false,
    bool newPeak = true,
    int tailMinutes = 0,
  }) {
    if (soft) {
      if (newPeak) {
        final peak = (_refractory.peaksLastHour + 1).clamp(1, kPeakCap);
        _arousalLevel = (_arousalLevel - softPeakCost(_arousalLevel, peak)).clamp(-100, 100);
        _heatLevel = HeatMeter.afterClimax(heat: _heatLevel, soft: true);
        final stamps = [..._refractory.peaks, 0];
        _refractory = Refractory.tenderness(
          stamps.length <= kPeakCap ? stamps : stamps.sublist(stamps.length - kPeakCap),
          tailMinutes: tailMinutes,
        );
      } else {
        _refractory = Refractory.tenderness(_refractory.peaks, keepTail: _refractory.tail);
      }
      return;
    }
    _refractory = fixedMinutes != null
        ? Refractory.fromMinutes(fixedMinutes, tailMinutes: tailMinutes)
        : Refractory.fromJudgeTurns(turns, tailMinutes: tailMinutes);
    _arousalLevel = 0;
    _heatLevel = HeatMeter.afterClimax(heat: _heatLevel, soft: false);
  }

  int applyEvalArousalDelta(int delta) {
    var effective = delta;
    var floor = -100;
    if (_refractory.running) {
      if (_refractory.soft) {
        if (effective > 0) effective = (effective / 2).round();
      } else {
        effective = (effective / 2).round();
        floor = _arousalLevel < -10 ? _arousalLevel : -10;
      }
    }
    final next = (_arousalLevel + effective).clamp(floor, 100);
    effective = next - _arousalLevel;
    _arousalLevel = next;
    return effective;
  }

  void setNsfwCooldownEnabled(bool enabled) {
    _nsfwCooldownEnabled = enabled;
  }

  void resetForFreshChat() {
    _loadedMemberId = null;
    _nsfwCooldownEnabled = false;
    _refractory = Refractory.none;
    _arousalLevel = 0;
    _heatLevel = 0;
  }

  void resetRuntimeArousalAndCooldown() {
    _arousalLevel = 0;
    _heatLevel = 0;
    _refractory = Refractory.none;
  }

  void seedFromV2OrExt({required bool nsfwCooldownEnabled}) {
    _nsfwCooldownEnabled = nsfwCooldownEnabled;
  }

  void loadNsfwScalars({
    required bool nsfwCooldownEnabled,
    required int arousalLevel,
    int heatLevel = 0,
    Refractory refractory = Refractory.none,
  }) {
    _loadedMemberId = null;
    _nsfwCooldownEnabled = nsfwCooldownEnabled;
    _arousalLevel = arousalLevel.clamp(-100, 100);
    _heatLevel = heatLevel.clamp(0, HeatMeter.maxHeat);
    _refractory = refractory;
  }

  void restoreNsfwFromRealismState(Map<String, dynamic> state) => _restoreFromSnapshot(state);

  void restoreNsfwFromMessageState(Map<String, dynamic> state) => _restoreFromSnapshot(state);

  T carry<T>(T Function() body) {
    final was = _carrying;
    _carrying = true;
    try {
      return body();
    } finally {
      _carrying = was;
    }
  }

  void _restoreFromSnapshot(Map<String, dynamic> state) {
    if (!_carrying && !chatSwitchOn) return;
    final al = state['arousalLevel'];
    _arousalLevel = (al is int ? al : (al is num ? al.toInt() : _arousalLevel)).clamp(-100, 100);
    final hl = state['heatLevel'];
    _heatLevel = (hl is num ? hl.toInt() : _heatLevel).clamp(0, HeatMeter.maxHeat);
    _refractory = Refractory.read(state) ?? _refractory;
  }

  void loadNsfwScalarsForSpeaker(String charId) {
    _loadedMemberId = charId;
    _arousalLevel = getGroupInt(charId, 'arousal');
    _heatLevel = getGroupInt(charId, 'heat').clamp(0, HeatMeter.maxHeat);

    final rawEnabled = getGroupValue(charId, 'nsfwCooldownEnabled');
    _nsfwCooldownEnabled = rawEnabled == true || rawEnabled == 1 || rawEnabled == 'true';

    _refractory = Refractory.read({for (final k in RefractoryKeys.all) k: getGroupValue(charId, k)}) ?? Refractory.none;
  }

  void saveNsfwScalarsToGroup(String charId) {
    setGroupValue(charId, 'arousal', _arousalLevel);
    setGroupValue(charId, 'heat', _heatLevel);
    setGroupValue(charId, 'nsfwCooldownEnabled', _nsfwCooldownEnabled);
    final snap = _refractory.toSnapshot();
    for (final e in snap.entries) {
      setGroupValue(charId, e.key, e.value);
    }
    for (final k in const [RefractoryKeys.soft, RefractoryKeys.peaks, RefractoryKeys.tail]) {
      if (!snap.containsKey(k)) setGroupValue(charId, k, null);
    }
  }
}
