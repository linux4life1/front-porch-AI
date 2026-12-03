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

@immutable
class SceneWash {
  const SceneWash(this.color, this.alpha);

  final Color color;
  final double alpha;

  static const SceneWash none = SceneWash(Color(0xFFFFFFFF), 0);
}

@immutable
class SceneConditionWash {
  const SceneConditionWash({required this.wash, required this.darken, required this.haze});

  final SceneWash wash;

  final double darken;

  final double haze;
}

const Map<String, SceneWash> kSceneDaypartWash = {
  'dawn': SceneWash(Color(0xFFF2A07B), 0.14),
  'morning': SceneWash(Color(0xFFFFE9C4), 0.08),
  'late_morning': SceneWash.none,
  'afternoon': SceneWash(Color(0xFFFFF3D6), 0.05),
  'evening': SceneWash(Color(0xFFE8913F), 0.14),
  'night': SceneWash(Color(0xFF122A4A), 0.32),
};

const Map<String, SceneConditionWash> kSceneConditionWash = {
  'clear': SceneConditionWash(wash: SceneWash.none, darken: 0, haze: 0),
  'cloudy': SceneConditionWash(wash: SceneWash(Color(0xFF9AA3AD), 0.08), darken: 0.08, haze: 0),
  'overcast': SceneConditionWash(wash: SceneWash(Color(0xFF7D858E), 0.16), darken: 0.18, haze: 0.05),
  'fog': SceneConditionWash(wash: SceneWash(Color(0xFFC9CED3), 0.10), darken: 0.05, haze: 0.40),
  'rain': SceneConditionWash(wash: SceneWash(Color(0xFF4B5B6E), 0.14), darken: 0.22, haze: 0.10),
  'storm': SceneConditionWash(wash: SceneWash(Color(0xFF1F2A38), 0.26), darken: 0.38, haze: 0.15),
  'snow': SceneConditionWash(wash: SceneWash(Color(0xFFDFE9F2), 0.10), darken: 0.06, haze: 0.20),
};

const Map<String, SceneWash> kSceneTempCast = {
  'cryogenic': SceneWash(Color(0xFF7FD3FF), 0.10),
  'cold': SceneWash(Color(0xFF9EC5E8), 0.08),
  'cool': SceneWash(Color(0xFFBCD7E8), 0.04),
  'mild': SceneWash.none,
  'warm': SceneWash(Color(0xFFFFD39B), 0.04),
  'hot': SceneWash(Color(0xFFFF9F5A), 0.08),
  'furnace': SceneWash(Color(0xFFFF6A2A), 0.14),
  'inferno': SceneWash(Color(0xFFFF3B1A), 0.20),
};

const Color kSceneHaze = Color(0xFFCDD2D8);

const Color kSceneShade = Color(0xFF0A0E14);

const double kSceneLightModeScale = 0.45;

@immutable
class SceneEffectPaints {
  const SceneEffectPaints({
    required this.rain,
    required this.snow,
    required this.cloud,
    required this.fog,
    required this.flash,
  });

  final Color rain;
  final Color snow;
  final Color cloud;
  final Color fog;
  final Color flash;
}

const SceneEffectPaints kSceneEffectPaintsDark = SceneEffectPaints(
  rain: Color(0x8CC8D7EB),
  snow: Color(0xE6FFFFFF),
  cloud: Color(0x668C96A2),
  fog: Color(0x8CA9B1BB),
  flash: Color(0x99F0F4FF),
);

const SceneEffectPaints kSceneEffectPaintsLight = SceneEffectPaints(
  rain: Color(0x734B5B6E),
  snow: Color(0xB3A9BCD0),
  cloud: Color(0x669AA3AD),
  fog: Color(0xB3C9CED3),
  flash: Color(0x66FFFFFF),
);

const Color kSceneSunHigh = Color(0xFFFFF0C8);
const Color kSceneSunLow = Color(0xFFFFB06A);

const Color kSceneMoon = Color(0xFFE8ECF6);
const Color kSceneMoonGlow = Color(0xFFDCE4FF);

const Color kSceneStarDark = Color(0xFFECF0FF);
const Color kSceneStarLight = Color(0xFF3C4664);

const Color kSceneHorizonDawn = Color(0xFFF2A07B);
const Color kSceneHorizonDusk = Color(0xFFE8913F);
