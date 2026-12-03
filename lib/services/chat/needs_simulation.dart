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
import 'package:front_porch_ai/services/chat/needs_simulation/needs_tables.dart';
import 'package:front_porch_ai/services/chat/needs_wear.dart';

class NeedsSimulation {
  final VoidCallback onNotify;
  final Future<void> Function() onSaveChat;

  final String Function() getTimeOfDay;
  final bool Function() getRealismEnabled;
  final bool Function() getObserverMode;
  final String Function() getCurrentSpeakerIdForRealism;
  final bool Function() getIsGroupNonObserverMode;
  final Map<String, int> Function(String charId) getGroupNeeds;
  final void Function(String charId, Map<String, int> needs) setGroupNeeds;
  final bool Function() getEnjoysLowHygiene;
  final bool Function() getNeedsSimEnabled;

  Map<String, int> _vector = {};

  Map<String, double> _wearCarry = {};
  String? _pendingCatastrophe;
  String? _lastSceneReason; // from model/Director for better chip reasons on scene deltas
  final Set<String> _hygieneCrisisAcked = {};

  NeedsSimulation({
    required this.onNotify,
    required this.onSaveChat,
    required this.getTimeOfDay,
    required this.getRealismEnabled,
    required this.getObserverMode,
    required this.getCurrentSpeakerIdForRealism,
    required this.getIsGroupNonObserverMode,
    required this.getGroupNeeds,
    required this.setGroupNeeds,
    required this.getEnjoysLowHygiene,
    required this.getNeedsSimEnabled,
  });

  Map<String, int> get vector => Map<String, int>.unmodifiable(_vector);
  Map<String, double> get wearCarry => Map<String, double>.unmodifiable(_wearCarry);
  String? get pendingCatastrophe => _pendingCatastrophe;
  Set<String> get hygieneCrisisAcked => Set<String>.unmodifiable(_hygieneCrisisAcked);

  static const List<String> needKeys = NeedsTables.needKeys;
  static const Map<String, int> needDefaults = NeedsTables.needDefaults;

  static Map<String, int> storedNeedsOrEmpty(Map<String, int>? raw) {
    if (raw == null || raw.isEmpty) return const {};
    return {for (final k in needKeys) k: raw[k] ?? (needDefaults[k] ?? 80)};
  }

  static Map<String, int> baselinesFromExtensions(FrontPorchExtensions? ext) {
    if (ext == null) return Map<String, int>.from(needDefaults);
    return {
      'hunger': ext.needsBaselineHunger,
      'bladder': ext.needsBaselineBladder,
      'energy': ext.needsBaselineEnergy,
      'social': ext.needsBaselineSocial,
      'fun': ext.needsBaselineFun,
      'hygiene': ext.needsBaselineHygiene,
      'comfort': ext.needsBaselineComfort,
    };
  }

  static const int needUrgentThreshold = 40;
  static const int needCriticalThreshold = 25;

  static const List<int> needStepUpperBounds = [0, 10, 25, 40, 55];

  static const Map<String, List<String>> needSteppedText = NeedsTables.needSteppedText;
  static const List<String> hygieneSteppedTextWhenEnjoysLow = NeedsTables.hygieneSteppedTextWhenEnjoysLow;
  static const Map<String, String> needCatastropheText = NeedsTables.needCatastropheText;
  static const Map<String, int> needPostCatastropheFloor = NeedsTables.needPostCatastropheFloor;
  static const List<String> catastropheNeeds = NeedsTables.catastropheNeeds;

  void initializeFresh() {
    _vector = Map<String, int>.from(needDefaults);
    _wearCarry = {};
    _pendingCatastrophe = null;
    _lastSceneReason = null;
    _hygieneCrisisAcked.clear();
  }

  void initializeFreshWithDefaults(Map<String, int> defaults) {
    _vector = Map<String, int>.from(defaults);
    _wearCarry = {};
    _pendingCatastrophe = null;
    _lastSceneReason = null;
    _hygieneCrisisAcked.clear();
  }

  void clearVector() {
    _vector.clear();
    _wearCarry = {};
    _pendingCatastrophe = null;
    _lastSceneReason = null;
    _hygieneCrisisAcked.clear();
  }

  Map<String, int> applyTimeWear({
    required Map<String, int> points,
    required Map<String, double> carry,
    required bool offScreen,
  }) {
    final taken = <String, int>{};
    for (final entry in points.entries) {
      final current = _vector[entry.key];
      if (current == null) continue;
      final next = wornBar(need: entry.key, current: current, drop: entry.value, offScreen: offScreen);
      if (next != current) {
        _vector[entry.key] = next;
        taken[entry.key] = current - next;
      }
    }
    _wearCarry = Map<String, double>.from(carry);
    return taken;
  }

  Map<String, int> applyLivedSkip(Map<String, int> bars, {bool keepCarry = false}) {
    final taken = <String, int>{};
    for (final entry in bars.entries) {
      final current = _vector[entry.key];
      if (current == null || current == entry.value) continue;
      _vector[entry.key] = entry.value;
      taken[entry.key] = current - entry.value;
    }
    if (!keepCarry) _wearCarry = {};
    return taken;
  }

  void resetBuffers() {
    _pendingCatastrophe = null;
    _lastSceneReason = null;
    _hygieneCrisisAcked.clear();
  }

  void applySceneImpact(NeedsImpact impact) {
    if (impact.deltas.isNotEmpty) {
      for (final entry in impact.deltas.entries) {
        final k = entry.key;
        if (_vector.containsKey(k)) {
          _vector[k] = (_vector[k]! + entry.value).clamp(0, 100);
        }
      }
    }
    if (impact.reason != null && impact.reason!.isNotEmpty) {
      _lastSceneReason = impact.reason;
    }
    onSaveChat();
    onNotify();
  }

  void applyNeedsDeltas(Map<String, int> deltas, {bool fromSexualActivity = false}) {
    applySceneImpact(NeedsImpact(deltas: deltas));
  }

  Map<String, dynamic> computeNeedsDeltasWithReasons(Map<String, int> pre) {
    final out = <String, dynamic>{};
    for (final k in needKeys) {
      final before = pre[k];
      if (before == null) continue;
      final after = _vector[k] ?? before;
      final delta = after - before;
      String reason = 'Stable';
      if (delta > 0) reason = 'Scene action';
      if (delta < 0) reason = 'Natural decay';
      if (_lastSceneReason != null && _lastSceneReason!.isNotEmpty) {
        reason = _lastSceneReason!;
      }
      if (delta != 0) {
        out[k] = {'delta': delta, 'reason': reason};
      }
    }
    return out;
  }

  void applyCatastropheIfNeeded({Iterable<String> ignore = const []}) {
    if (!getNeedsSimEnabled() || !getRealismEnabled()) return;
    if (_pendingCatastrophe != null) return; // one pending event at a time
    final speaker = getCurrentSpeakerIdForRealism();
    if ((_vector['hygiene'] ?? 80) > 0) {
      _hygieneCrisisAcked.remove(speaker);
    }
    final enjoysLow = getEnjoysLowHygiene();
    String? worst;
    int worstVal = 1; // only needs at 0 or below qualify
    for (final key in catastropheNeeds) {
      if (ignore.contains(key)) continue;
      if (key == 'hygiene' && enjoysLow) continue;
      if (key == 'hygiene' && _hygieneCrisisAcked.contains(speaker)) continue;
      final v = _vector[key];
      if (v == null) continue;
      if (v <= 0 && v < worstVal) {
        worstVal = v;
        worst = key;
      }
    }
    if (worst == null) return;
    _pendingCatastrophe = needCatastropheText[worst];
    if (worst == 'hygiene') {
      _hygieneCrisisAcked.add(speaker);
    }
    final floor = needPostCatastropheFloor[worst];
    if (floor != null) {
      _vector[worst] = floor;
    }
    debugPrint(
      '[Realism:Needs] ⚠️ CATASTROPHE armed for $worst'
      '${floor == null ? ' (no floor)' : ' → floor $floor'}',
    );
  }

  void restoreFromSnapshot(Map<dynamic, dynamic> needsData) {
    if (needsData['vector'] is Map) {
      final raw = needsData['vector'] as Map;
      _vector = {
        for (final e in raw.entries)
          if (e.value is num) e.key.toString(): (e.value as num).toInt(),
      };
    }
    final ack = needsData['hygiene_crisis_acked'];
    if (ack is List) {
      _hygieneCrisisAcked
        ..clear()
        ..addAll(ack.map((e) => e.toString()));
    }
    final carry = needsData[kNeedsWearCarryKey];
    _wearCarry = carry is Map ? wearCarryFrom(carry) : {};
    _lastSceneReason = null;
  }

  void clearLastSceneReason() {
    _lastSceneReason = null;
  }

  void consumePendingCatastrophe() {
    _pendingCatastrophe = null;
  }

  int getNeedStep(String need, int value) {
    for (int s = 0; s < needStepUpperBounds.length; s++) {
      if (value <= needStepUpperBounds[s]) return s;
    }
    return 5;
  }

  int getInjectionEffectiveStep(String need, int value, {bool? enjoysLowHygieneOverride}) {
    final enjoysLow = enjoysLowHygieneOverride ?? getEnjoysLowHygiene();
    if (enjoysLow && need == 'hygiene') {
      return getNeedStep(need, 100 - value);
    }
    return getNeedStep(need, value);
  }

  List<({String key, int value, int effectiveStep})> getLowNeedsForInjection(
    Map<String, int> vector, {
    bool? enjoysLowHygieneOverride,
  }) {
    if (vector.isEmpty) return const [];
    final ranked =
        [
          for (final e in vector.entries)
            (
              key: e.key,
              value: e.value,
              effectiveStep: getInjectionEffectiveStep(
                e.key,
                e.value,
                enjoysLowHygieneOverride: enjoysLowHygieneOverride,
              ),
            ),
        ]..sort((a, b) {
          final byStep = a.effectiveStep.compareTo(b.effectiveStep);
          return byStep != 0 ? byStep : a.value.compareTo(b.value);
        });
    return ranked.where((e) => e.effectiveStep <= needStepUpperBounds.length - 1).take(3).toList();
  }
}
