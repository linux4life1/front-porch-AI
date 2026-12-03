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
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/world_chain.dart';

class ChatWeather {
  ChatWeather(this._g);

  final RealismGraph _g;

  TimeService get _timeService => _g.time;
  String? get _sessionId => _g.session.currentSessionId;

  Biome get activeChatBiome => _biomeAtDay(_timeService.dayCount);

  Biome _biomeAtDay(int day) => _g.places.biomes.biomeAt(day);

  DailyWeather? get currentWeather {
    final storage = _g.deps.services.storage;
    if (!_g.controls.clockRunning || !storage.realismSettings.weatherEnabled) {
      return null;
    }
    final primaryId = _g.places.primaryId;
    final chain = primaryId == null ? const <World>[] : _g.deps.services.worlds.chainFor(primaryId);
    if (!chainAllowsClimate(chain)) {
      return null;
    }
    final seed = _sessionId;
    if (seed == null) return null;
    return WeatherEngine.weatherFor(
      sessionSeed: seed,
      dayCount: _timeService.dayCount,
      date: _timeService.clock,
      biomeAtDay: _biomeAtDay,
    );
  }

  DailyWeather? get upcomingWeather {
    if (currentWeather == null) return null;
    return WeatherEngine.weatherFor(
      sessionSeed: _sessionId!,
      dayCount: _timeService.dayCount + 1,
      date: _timeService.clock.add(const Duration(days: 1)),
      biomeAtDay: _biomeAtDay,
    );
  }

  SegmentWeather? get currentSegmentWeather {
    if (currentWeather == null) return null;
    return WeatherSegments.segmentWeatherFor(
      sessionSeed: _sessionId!,
      dayCount: _timeService.dayCount,
      date: _timeService.clock,
      hour: _timeService.clock.hour,
      biomeAtDay: _biomeAtDay,
    );
  }

  SegmentWeather? get previousSegmentWeather {
    final now = currentSegmentWeather;
    return now == null ? null : previousSegmentBefore(now);
  }

  SegmentWeather? previousSegmentBefore(SegmentWeather now) {
    final day = _timeService.dayCount;
    return switch (now.segment) {
      DaySegment.morning =>
        day <= 1
            ? null
            : WeatherSegments.segmentWeatherFor(
                sessionSeed: _sessionId!,
                dayCount: day - 1,
                date: _timeService.clock.subtract(const Duration(days: 1)),
                hour: 23,
                biomeAtDay: _biomeAtDay,
              ),
      DaySegment.afternoon => _segmentAt(7),
      DaySegment.evening => _segmentAt(14),
      DaySegment.night => _segmentAt(18),
    };
  }

  SegmentWeather _segmentAt(int hour) => WeatherSegments.segmentWeatherFor(
    sessionSeed: _sessionId!,
    dayCount: _timeService.dayCount,
    date: _timeService.clock,
    hour: hour,
    biomeAtDay: _biomeAtDay,
  );
}
