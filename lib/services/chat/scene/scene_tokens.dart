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

import 'package:flutter/material.dart';

import 'package:front_porch_ai/ui/theme/scene_palette.dart';
import 'package:front_porch_ai/ui/theme/web_theme_tokens.dart';
import '../story_clock.dart';
import '../weather_engine.dart';
import 'scene_effects.dart';
import 'scene_sound.dart';
import 'scene_sky.dart';

@immutable
class SceneLayer {
  const SceneLayer(this.color, this.alpha);
  final Color color;
  final double alpha;

  Color get paint => color.withValues(alpha: alpha);

  @override
  bool operator ==(Object other) => other is SceneLayer && other.color == color && other.alpha == alpha;

  @override
  int get hashCode => Object.hash(color, alpha);
}

@immutable
class SceneTokens {
  const SceneTokens({
    required this.daypart,
    required this.condition,
    required this.temp,
    required this.layers,
    required this.haze,
    required this.dark,
    this.level = SceneLevel.tint,
    this.seed = 0,
    this.effects = SceneEffectSpec.none,
    this.pauseWhileGenerating = true,
    this.sky,
    this.base,
    this.overlay,
  });

  final String daypart;
  final String condition;
  final String temp;

  final List<SceneLayer> layers;

  final double haze;

  final bool dark;

  final SceneLevel level;

  final int seed;

  final SceneEffectSpec effects;

  final bool pauseWhileGenerating;

  final SceneSky? sky;

  final SceneSoundSource? base;
  final SceneSoundSource? overlay;

  SceneTokens withAmbience(SceneSoundSource? base, SceneSoundSource? overlay) => SceneTokens(
    daypart: daypart,
    condition: condition,
    temp: temp,
    layers: layers,
    haze: haze,
    dark: dark,
    level: level,
    seed: seed,
    effects: effects,
    pauseWhileGenerating: pauseWhileGenerating,
    sky: sky,
    base: base,
    overlay: overlay,
  );

  SceneEffectPaints get paints => dark ? kSceneEffectPaintsDark : kSceneEffectPaintsLight;

  bool get hasEffects => level == SceneLevel.effects && !effects.isEmpty;

  bool get hasMotion => hasEffects || (level == SceneLevel.effects && sky != null);

  Color compositeOver(Color ground) {
    var c = ground;
    for (final l in layers) {
      c = Color.alphaBlend(l.paint, c);
    }
    if (haze > 0) {
      c = Color.alphaBlend(kSceneHaze.withValues(alpha: hazeEdgeAlpha), c);
    }
    return c;
  }

  double get hazeCentreAlpha => haze * 0.08;
  double get hazeEdgeAlpha => haze * 0.25;

  Map<String, Object> toModeWire() => {
    'layers': [for (final l in layers) WebThemeTokens.css(l.paint)],
    'haze': haze,
    'hazeCentre': WebThemeTokens.css(kSceneHaze.withValues(alpha: hazeCentreAlpha)),
    'hazeEdge': WebThemeTokens.css(kSceneHaze.withValues(alpha: hazeEdgeAlpha)),
    if (level == SceneLevel.effects)
      'paints': {
        'rain': WebThemeTokens.css(paints.rain),
        'snow': WebThemeTokens.css(paints.snow),
        'cloud': WebThemeTokens.css(paints.cloud),
        'fog': WebThemeTokens.css(paints.fog),
        'fogClear': WebThemeTokens.css(paints.fog.withValues(alpha: 0)),
        'flash': WebThemeTokens.css(paints.flash),
      },
  };

  Map<String, Object> skyPaintsWire() => {
    'scale': dark ? 1.0 : kSceneLightModeScale,
    'stops': [
      for (final s in kSceneSkyStops) {'at': s.at, 'colour': WebThemeTokens.css(s.color), 'alpha': s.alpha},
    ],
    'sunHigh': WebThemeTokens.css(kSceneSunHigh),
    'sunLow': WebThemeTokens.css(kSceneSunLow),
    'moon': WebThemeTokens.css(kSceneMoon),
    'moonGlow': WebThemeTokens.css(kSceneMoonGlow),
    'star': WebThemeTokens.css(dark ? kSceneStarDark : kSceneStarLight),
    'dawn': WebThemeTokens.css(kSceneHorizonDawn),
    'dusk': WebThemeTokens.css(kSceneHorizonDusk),
  };

  static Map<String, Object> wireOf({required SceneTokens dark, required SceneTokens light}) => {
    'daypart': dark.daypart,
    'condition': dark.condition,
    'temp': dark.temp,
    'level': dark.level.key,
    'seed': dark.seed,
    'pauseWhileGenerating': dark.pauseWhileGenerating,
    'effects': dark.effects.toWire(),
    if (dark.sky != null) 'sky': {...dark.sky!.toWire(), 'dark': dark.skyPaintsWire(), 'light': light.skyPaintsWire()},
    'dark': dark.toModeWire(),
    'light': light.toModeWire(),
  };

  @override
  bool operator ==(Object other) =>
      other is SceneTokens &&
      other.daypart == daypart &&
      other.condition == condition &&
      other.temp == temp &&
      other.haze == haze &&
      other.dark == dark &&
      other.level == level &&
      other.seed == seed &&
      other.effects == effects &&
      other.pauseWhileGenerating == pauseWhileGenerating &&
      other.sky == sky &&
      other.base == base &&
      other.overlay == overlay &&
      _sameLayers(other.layers, layers);

  static bool _sameLayers(List<SceneLayer> a, List<SceneLayer> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode =>
      Object.hash(daypart, condition, temp, haze, dark, layers.length, level, seed, effects, sky, base, overlay);
}

class SceneSim {
  SceneSim._();

  static SceneTokens resolve({
    required String daypart,
    required WeatherCondition condition,
    required TempBand temp,
    required bool dark,
    SceneLevel level = SceneLevel.tint,
    int seed = 0,
    bool pauseWhileGenerating = true,
    int? minute,
    double moonPhase = 0.5,
  }) {
    final scale = dark ? 1.0 : kSceneLightModeScale;
    final skyMinute = minute ?? sceneMinuteOf(StoryClock.representativeTime(DateTime.utc(2000), daypart));
    final day = kSceneDaypartWash[daypart] ?? SceneWash.none;
    final cond = kSceneConditionWash[condition.name] ?? kSceneConditionWash['clear']!;
    final cast = kSceneTempCast[temp.name] ?? SceneWash.none;
    final layers = <SceneLayer>[
      SceneLayer(kSceneShade, cond.darken * scale),
      SceneLayer(day.color, day.alpha * scale),
      SceneLayer(cond.wash.color, cond.wash.alpha * scale),
      SceneLayer(cast.color, cast.alpha * scale),
    ];
    return SceneTokens(
      daypart: daypart,
      condition: condition.name,
      temp: temp.name,
      layers: [
        for (final l in layers)
          if (l.alpha > 0) l,
      ],
      haze: cond.haze * scale,
      dark: dark,
      level: level,
      seed: seed,
      effects: SceneEffectSpec.forCondition(condition.name),
      pauseWhileGenerating: pauseWhileGenerating,
      sky: SceneSky.resolve(minute: skyMinute, moonPhase: moonPhase, condition: condition.name),
    );
  }
}
