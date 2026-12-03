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

import 'package:front_porch_ai/services/chat/chat.dart';

class WeatherInjection {
  final SegmentWeather? Function() getWeather;
  final SegmentWeather? Function() getPreviousSegment;
  final DailyWeather? Function() getUpcoming;

  final bool Function()? suppressForeshadow;

  final Biome Function()? getBiome;

  WeatherInjection({
    required this.getWeather,
    required this.getPreviousSegment,
    required this.getUpcoming,
    this.suppressForeshadow,
    this.getBiome,
  });

  String buildWeatherInjection() {
    final w = getWeather();
    if (w == null) return '';
    final biome = getBiome?.call();
    final parts = <String>[biome != null ? skinnedProse(w, biome) : WeatherSegments.prose(w)];
    final customSeason = biome == null ? null : seasonDisplayName(w.day.season, biome.seasonLabels);
    if (customSeason != null && customSeason.isNotEmpty && customSeason != w.day.season) {
      parts.add('It is $customSeason.');
    }
    final prev = getPreviousSegment();
    if (prev != null) {
      final shift = biome != null ? skinnedTransition(prev, w, biome) : WeatherSegments.transition(prev, w);
      if (shift.isNotEmpty) parts.add(shift);
    }
    if (suppressForeshadow?.call() == true) {
      return parts.join(' ');
    }
    final next = getUpcoming();
    if (next != null) {
      final sign = biome != null ? skinnedForeshadow(w.day, next, biome) : WeatherEngine.foreshadow(w.day, next);
      if (sign.isNotEmpty) parts.add(sign);
    }
    return parts.join(' ');
  }
}
