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

import 'package:front_porch_ai/database/database.dart';

import 'growth_boons_bogies.dart';

class GrowthPhysics {
  GrowthPhysics._(); // static namespace, never instantiated

  static const double kNewRingStrength = 0.30;

  static const double kDistillSeedStrength = 0.60;

  static const double kReinforceStep = 0.20;

  static const double kFadePerPass = 0.05;

  static const double kDevelopingThreshold = 0.35;
  static const double kEstablishedThreshold = 0.8;

  static const int kMaxNewRingsPerPass = 2;

  static const int kMaxActiveRings = 12;

  static const int kInjectedRings = 8;

  static const int kReservedFreshSlots = 2;
  static const int kReservedBoonSlots = 2;

  static const int kRingMaxChars = 200;

  static const String kArchiveCategory = 'archive';

  static bool isEstablished(GrowthRingData ring) => ring.strength >= kEstablishedThreshold;

  static String tierOf(GrowthRingData ring) {
    if (ring.strength >= kEstablishedThreshold) return 'established';
    if (ring.strength >= kDevelopingThreshold) return 'developing';
    return 'emerging';
  }

  static double reinforced(double strength) => (strength + kReinforceStep).clamp(0.0, 1.0);

  static double fadedStrength(GrowthRingData ring) {
    if (ring.pinned || isEstablished(ring)) return ring.strength;
    return (ring.strength - kFadePerPass).clamp(0.0, 1.0);
  }

  static GrowthRingData? capVictim(List<GrowthRingData> activeRings) {
    GrowthRingData? weakest;
    for (final ring in activeRings) {
      if (ring.pinned || isEstablished(ring)) continue;
      if (weakest == null || ring.strength < weakest.strength) weakest = ring;
    }
    return weakest;
  }

  static List<GrowthRingData> injectionSelection(List<GrowthRingData> activeRings) {
    activeRings = activeRings.where((r) => r.category != 'bogey').toList(growable: false);
    if (activeRings.length <= kInjectedRings) return activeRings;
    final reserved = {
      ...activeRings.where((r) => !isEstablished(r)).take(kReservedFreshSlots),
      ...activeRings.where(BoonsBogies.isBoon).take(kReservedBoonSlots),
    };
    final chosen = {...reserved, ...activeRings.where((r) => !reserved.contains(r)).take(kInjectedRings - reserved.length)};
    return activeRings.where(chosen.contains).toList();
  }

  static String injectionLine(GrowthRingData ring, {String? charName}) {
    if (BoonsBogies.isBoon(ring)) {
      final fluency = switch (BoonsBogies.tierOf(ring)) {
        'master' => 'Second nature, even under pressure',
        'skilled' => 'Practiced and reliable',
        _ => 'A knack that takes effort and can misfire',
      };
      return '$fluency: ${ring.content}';
    }
    switch (tierOf(ring)) {
      case 'established':
        return ring.content;
      case 'developing':
        return 'Increasingly, ${_foldFirst(ring.content, charName)}';
      default:
        return 'Lately, ${_foldFirst(ring.content, charName)}';
    }
  }

  static String _foldFirst(String s, String? charName) {
    if (s.isEmpty) return s;
    if (charName != null && charName.isNotEmpty && s.startsWith(charName)) {
      return s;
    }
    final first = s[0];
    if (first != first.toLowerCase() && s.length > 1 && s[1] == s[1].toLowerCase()) {
      return first.toLowerCase() + s.substring(1);
    }
    return s;
  }
}
