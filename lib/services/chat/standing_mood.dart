// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'package:front_porch_ai/services/chat/mood_baseline.dart';
import 'package:front_porch_ai/services/chat/needs_simulation.dart';
import 'package:front_porch_ai/services/chat/realism_scope.dart';
import 'package:front_porch_ai/services/chat/weather_engine.dart';

class StandingMood {
  StandingMood(this._scope, {required this.weather, required this.needsActive});

  final RealismScope _scope;

  final DailyWeather? Function() weather;

  final bool Function() needsActive;

  NeedsSimulation get _needsSimulation => _scope.needs();

  MoodBaseline get _standingMood {
    if (!_scope.realismSettings().standingMoodEnabled) {
      return MoodBaseline.neutral;
    }
    return deriveMoodBaseline(
      needs: needsActive() ? _needsSimulation.vector : const {},
      timeOfDay: _scope.clockRunning() ? _scope.time().timeOfDay : '',
      weather: weather(),
    );
  }

  String get summary => _standingMood.summary;

  String get injection => _standingMood.injection;

  void stamp(Map<String, dynamic> metadata) {
    final mood = _standingMood;
    if (mood.isNeutral) return;
    metadata['mood_context'] = mood.toJson();
  }
}
