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

import 'package:front_porch_ai/ui/theme/appearance_options.dart';
import 'package:front_porch_ai/ui/theme/themes/app_theme_id.dart';
import '../weather_engine.dart';
import '../weather_segments.dart';
import 'scene_effects.dart';
import 'scene_rng.dart';
import 'scene_tokens.dart';

class SceneGate {
  SceneGate._();

  static SceneTokens? resolve({
    required AmbientScene level,
    AppThemeId? theme,
    required DailyWeather? day,
    SegmentWeather? segment,
    required String daypart,
    required bool dark,
    String sessionSeed = '',
    int dayCount = 0,
    bool pauseWhileGenerating = true,
    int? minute,
    double moonPhase = 0.5,
  }) {
    final allowed = sceneLevelFor(level, theme);
    if (allowed == null || day == null) return null;
    final condition = segment?.condition ?? day.condition;
    return SceneSim.resolve(
      daypart: daypart,
      condition: condition,
      temp: day.temp,
      dark: dark,
      level: allowed,
      minute: minute,
      moonPhase: moonPhase,
      seed: allowed == SceneLevel.effects
          ? sceneSeed(sessionSeed: sessionSeed, dayCount: dayCount, daypart: daypart, condition: condition.name)
          : 0,
      pauseWhileGenerating: pauseWhileGenerating,
    );
  }
}

SceneLevel? sceneLevelFor(AmbientScene scene, AppThemeId? theme) => switch (scene) {
  AmbientScene.off => null,
  AmbientScene.tint => SceneLevel.tint,
  AmbientScene.effects => theme == AppThemeId.highContrast ? SceneLevel.tint : SceneLevel.effects,
};
