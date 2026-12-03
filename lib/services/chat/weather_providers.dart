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

import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'package:front_porch_ai/services/chat/weather_engine.dart';
import 'package:front_porch_ai/services/chat/weather_segments.dart';

part 'weather_providers.g.dart';

@riverpod
DailyWeather dailyWeather(Ref ref, {required String sessionSeed, required int dayCount, required DateTime date}) =>
    WeatherEngine.weatherFor(sessionSeed: sessionSeed, dayCount: dayCount, date: date);

@riverpod
SegmentWeather segmentWeather(
  Ref ref, {
  required String sessionSeed,
  required int dayCount,
  required DateTime date,
  required int hour,
}) => WeatherSegments.segmentWeatherFor(sessionSeed: sessionSeed, dayCount: dayCount, date: date, hour: hour);
