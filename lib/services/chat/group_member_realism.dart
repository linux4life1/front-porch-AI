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

library;

import 'package:front_porch_ai/services/chat/inner_life.dart';
import 'package:front_porch_ai/services/chat/pockets.dart';
import 'package:front_porch_ai/services/chat/needs_wear.dart';
import 'away_self_care.dart';
import 'package:front_porch_ai/services/chat/refractory.dart';
import 'package:front_porch_ai/services/chat/group_realism_keys.dart';

export 'package:front_porch_ai/services/chat/group_realism_keys.dart';

class GroupMemberRealism {
  GroupMemberRealism() : _data = <String, dynamic>{};

  GroupMemberRealism.fromJson(Map<dynamic, dynamic> raw) : _data = _deepCopy(raw);

  static Map<String, dynamic> _deepCopy(Map<dynamic, dynamic> src) => <String, dynamic>{
    for (final e in src.entries)
      e.key.toString(): e.value is Map ? _deepCopy(e.value as Map) : (e.value is List ? List<dynamic>.from(e.value as List) : e.value),
  };

  final Map<String, dynamic> _data;

  Map<String, dynamic> toJson() => _data;

  bool get isEmpty => _data.isEmpty;
  bool get isNotEmpty => _data.isNotEmpty;

  int? _int(String k) {
    final v = _data[k];
    return v is num ? v.toInt() : null;
  }

  String? _string(String k) {
    final v = _data[k];
    return v is String ? v : null;
  }

  bool? _bool(String k) {
    final v = _data[k];
    return v is bool ? v : null;
  }

  int? get affection => _int(GroupRealismKeys.affection);
  set affection(int? v) => _data[GroupRealismKeys.affection] = v;
  int? get longTermScore => _int(GroupRealismKeys.longTermScore);
  set longTermScore(int? v) => _data[GroupRealismKeys.longTermScore] = v;
  int? get trust => _int(GroupRealismKeys.trust);
  set trust(int? v) => _data[GroupRealismKeys.trust] = v;
  String? get fixation => _string(GroupRealismKeys.fixation);
  set fixation(String? v) => _data[GroupRealismKeys.fixation] = v;
  int? get fixationLifespan => _int(GroupRealismKeys.fixationLifespan);
  set fixationLifespan(int? v) => _data[GroupRealismKeys.fixationLifespan] = v;
  String? get spatialStance => _string(GroupRealismKeys.spatialStance);
  set spatialStance(String? v) => _data[GroupRealismKeys.spatialStance] = v;
  bool? get withUser => _bool(GroupRealismKeys.withUser);

  set withUser(bool? v) {
    if (awayHeld && v != false) return;
    if (v == null) {
      _data.remove(GroupRealismKeys.withUser);
    } else {
      _data[GroupRealismKeys.withUser] = v;
    }
  }

  bool get awayHeld => _bool(GroupRealismKeys.awayHeld) ?? false;
  set awayHeld(bool v) {
    if (v) {
      _data[GroupRealismKeys.awayHeld] = true;
    } else {
      _data.remove(GroupRealismKeys.awayHeld);
    }
  }

  int? get relationshipTier => _int(GroupRealismKeys.relationshipTier);
  set relationshipTier(int? v) => _data[GroupRealismKeys.relationshipTier] = v;
  int? get longTermTier => _int(GroupRealismKeys.longTermTier);
  set longTermTier(int? v) => _data[GroupRealismKeys.longTermTier] = v;
  bool? get trustRepairPending => _bool(GroupRealismKeys.trustRepairPending);
  set trustRepairPending(bool? v) => _data[GroupRealismKeys.trustRepairPending] = v;

  // v76 trust split slot fields. Nullable getters: a pre-upgrade member has
  // no key, and readers fall back through the single accessors (seed from
  // slot trust, 999 for the breach clock) rather than through these.
  int? get longTermTrust => _int(GroupRealismKeys.longTermTrust);
  set longTermTrust(int? v) => _data[GroupRealismKeys.longTermTrust] = v;
  int? get turnsSinceTrustCheck => _int(GroupRealismKeys.turnsSinceTrustCheck);
  set turnsSinceTrustCheck(int? v) =>
      _data[GroupRealismKeys.turnsSinceTrustCheck] = v;
  int? get turnsSinceTrustDecayCheck =>
      _int(GroupRealismKeys.turnsSinceTrustDecayCheck);
  set turnsSinceTrustDecayCheck(int? v) =>
      _data[GroupRealismKeys.turnsSinceTrustDecayCheck] = v;
  int? get turnsSinceTrustChange =>
      _int(GroupRealismKeys.turnsSinceTrustChange);
  set turnsSinceTrustChange(int? v) =>
      _data[GroupRealismKeys.turnsSinceTrustChange] = v;
  int? get trustCapLevel => _int(GroupRealismKeys.trustCapLevel);
  set trustCapLevel(int? v) => _data[GroupRealismKeys.trustCapLevel] = v;
  int? get trustBreachLevel => _int(GroupRealismKeys.trustBreachLevel);
  set trustBreachLevel(int? v) => _data[GroupRealismKeys.trustBreachLevel] = v;
  int? get turnsSinceTrustBreach =>
      _int(GroupRealismKeys.turnsSinceTrustBreach);
  set turnsSinceTrustBreach(int? v) =>
      _data[GroupRealismKeys.turnsSinceTrustBreach] = v;
  int? get trustCapHostility => _int(GroupRealismKeys.trustCapHostility);
  set trustCapHostility(int? v) =>
      _data[GroupRealismKeys.trustCapHostility] = v;

  int? get arousal => _int(GroupRealismKeys.arousal);
  set arousal(int? v) => _data[GroupRealismKeys.arousal] = v;
  int? get heat => _int(GroupRealismKeys.heat);
  set heat(int? v) => _data[GroupRealismKeys.heat] = v;
  bool? get nsfwCooldownEnabled => _bool(GroupRealismKeys.nsfwCooldownEnabled);
  set nsfwCooldownEnabled(bool? v) => _data[GroupRealismKeys.nsfwCooldownEnabled] = v;

  Refractory get refractory => Refractory.read(_data) ?? Refractory.none;
  set refractory(Refractory v) {
    final snap = v.toSnapshot();
    for (final k in const [RefractoryKeys.soft, RefractoryKeys.peaks, RefractoryKeys.tail]) {
      if (!snap.containsKey(k)) _data.remove(k);
    }
    _data.addAll(snap);
  }

  String? get emotion => _string(GroupRealismKeys.emotion);
  set emotion(String? v) => _data[GroupRealismKeys.emotion] = v;
  String? get emotionIntensity => _string(GroupRealismKeys.emotionIntensity);
  set emotionIntensity(String? v) => _data[GroupRealismKeys.emotionIntensity] = v;
  String? get emotionCause => _string(GroupRealismKeys.emotionCause);
  set emotionCause(String? v) => _data[GroupRealismKeys.emotionCause] = v;
  InnerLife get innerLife => InnerLife.read(_data[GroupRealismKeys.innerLife]);
  set innerLife(InnerLife value) {
    if (value.feelings.isEmpty) {
      _data.remove(GroupRealismKeys.innerLife);
    } else {
      _data[GroupRealismKeys.innerLife] = value.json;
    }
  }

  int? get emotionHeldTurns => _int(GroupRealismKeys.emotionHeldTurns);
  set emotionHeldTurns(int? v) => _data[GroupRealismKeys.emotionHeldTurns] = v;

  Pockets? _pocketsCache;

  Pockets? get pockets {
    final cached = _pocketsCache;
    if (cached != null) return cached;
    final v = _data[GroupRealismKeys.pockets];
    return v is Map ? _pocketsCache = Pockets.fromJson(v) : null;
  }

  set pockets(Pockets? v) {
    _pocketsCache = v;
    if (v == null) {
      _data.remove(GroupRealismKeys.pockets);
    } else {
      _data[GroupRealismKeys.pockets] = v.toJson();
    }
  }

  bool? get pocketsSwitch => _bool(GroupRealismKeys.pocketsSwitch);
  set pocketsSwitch(bool? v) {
    if (v == null) {
      _data.remove(GroupRealismKeys.pocketsSwitch);
    } else {
      _data[GroupRealismKeys.pocketsSwitch] = v;
    }
  }

  bool? get realismSwitch => _bool(GroupRealismKeys.realismSwitch);
  set realismSwitch(bool? v) => _putBool(GroupRealismKeys.realismSwitch, v);
  bool? get bbSwitch => _bool(GroupRealismKeys.bbSwitch);
  set bbSwitch(bool? v) => _putBool(GroupRealismKeys.bbSwitch, v);
  bool? get needsSwitch => _bool(GroupRealismKeys.needsSwitch);
  set needsSwitch(bool? v) => _putBool(GroupRealismKeys.needsSwitch, v);
  bool? get innerLifeSwitch => _bool(GroupRealismKeys.innerLifeSwitch);
  set innerLifeSwitch(bool? v) => _putBool(GroupRealismKeys.innerLifeSwitch, v);

  bool? get afterglowSwitch => _bool(GroupRealismKeys.afterglowSwitch);
  set afterglowSwitch(bool? v) => _putBool(GroupRealismKeys.afterglowSwitch, v);
  bool? get objectivesSwitch => _bool(GroupRealismKeys.objectivesSwitch);
  set objectivesSwitch(bool? v) => _putBool(GroupRealismKeys.objectivesSwitch, v);

  bool? get chaosSwitch => _bool(GroupRealismKeys.chaosSwitch);
  set chaosSwitch(bool? v) => _putBool(GroupRealismKeys.chaosSwitch, v);
  bool? get chaosNsfw => _bool(GroupRealismKeys.chaosNsfwSwitch);
  set chaosNsfw(bool? v) => _putBool(GroupRealismKeys.chaosNsfwSwitch, v);
  int get chaosPressure => _int(GroupRealismKeys.chaosPressure) ?? 0;
  set chaosPressure(int? v) => _putNum(GroupRealismKeys.chaosPressure, v);
  int get chaosCooldown => _int(GroupRealismKeys.chaosCooldown) ?? 0;
  set chaosCooldown(int? v) => _putNum(GroupRealismKeys.chaosCooldown, v);

  String? get chaosPendingEvent => _string(GroupRealismKeys.chaosPendingEvent);
  set chaosPendingEvent(String? v) => _putString(GroupRealismKeys.chaosPendingEvent, v);

  bool get chaosEventDelivered => _bool(GroupRealismKeys.chaosEventDelivered) ?? false;
  set chaosEventDelivered(bool? v) => _putBool(GroupRealismKeys.chaosEventDelivered, v);

  void _putNum(String key, int? v) {
    if (v == null) {
      _data.remove(key);
    } else {
      _data[key] = v;
    }
  }

  void _putString(String key, String? v) {
    if (v == null) {
      _data.remove(key);
    } else {
      _data[key] = v;
    }
  }

  void _putBool(String key, bool? v) {
    if (v == null) {
      _data.remove(key);
    } else {
      _data[key] = v;
    }
  }

  Map<String, dynamic> get povMemory {
    final raw = _data[GroupRealismKeys.povMemory];
    return raw is Map ? _deepCopy(raw) : {};
  }

  set povMemory(Map<String, dynamic> value) =>
      _data[GroupRealismKeys.povMemory] = value;

  AwayCare get awayCare => AwayCare.from(_data[GroupRealismKeys.awayCare]);
  set awayCare(AwayCare value) {
    if (value.kind == null && value.recent.isEmpty) {
      _data.remove(GroupRealismKeys.awayCare);
    } else {
      _data[GroupRealismKeys.awayCare] = value.toJson();
    }
  }

  Map<String, int>? get needs => _intMap(GroupRealismKeys.needs);
  set needs(Map<String, int>? v) => _data[GroupRealismKeys.needs] = v;
  Map<String, double> get needsWearCarry {
    final raw = _data[GroupRealismKeys.needsWearCarry];
    return raw is Map ? wearCarryFrom(raw) : const {};
  }

  set needsWearCarry(Map<String, double> v) => _data[GroupRealismKeys.needsWearCarry] = Map<String, double>.from(v);

  Map<String, int>? get relationships => _intMap(GroupRealismKeys.relationships);
  set relationships(Map<String, int>? v) => _data[GroupRealismKeys.relationships] = v;

  Map<String, int>? _intMap(String key) {
    final raw = _data[key];
    if (raw is! Map) return null;
    final out = <String, int>{};
    raw.forEach((k, v) {
      if (v is num) out[k.toString()] = v.toInt();
    });
    return out;
  }

  dynamic valueFor(String key) {
    assert(
      GroupRealismKeys.runtime.contains(key),
      'unknown group-realism key "$key" — add it to GroupRealismKeys '
      'instead of reviving stringly access',
    );
    return _data[key];
  }

  void setValue(String key, dynamic v) {
    assert(
      GroupRealismKeys.runtime.contains(key),
      'unknown group-realism key "$key" — add it to GroupRealismKeys '
      'instead of reviving stringly access',
    );
    if (v == null) {
      _data.remove(key);
    } else {
      _data[key] = v;
    }
  }
}
