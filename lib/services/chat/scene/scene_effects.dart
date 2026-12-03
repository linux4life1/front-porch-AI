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

import 'package:front_porch_ai/ui/theme/scene_palette.dart';

enum SceneLevel {
  tint,
  effects;

  String get key => name;
}

enum SceneEffectKind { none, rain, snow, clouds, fog }

const int kSceneParticleCap = 400;

const int kSceneFogBlobs = 7;
const double kSceneFogHazeFloor = 0.3;

@immutable
class SceneEffectSpec {
  const SceneEffectSpec({
    required this.kind,
    this.density = 0,
    this.clouds = 0,
    this.fog = false,
    this.lightning = false,
    this.wind = 0,
  });

  final SceneEffectKind kind;

  final double density;

  final int clouds;

  final bool fog;

  final bool lightning;

  final double wind;

  static const SceneEffectSpec none = SceneEffectSpec(kind: SceneEffectKind.none);

  static SceneEffectSpec forCondition(String condition) {
    final fog = (kSceneConditionWash[condition]?.haze ?? 0) > kSceneFogHazeFloor;
    return switch (condition) {
      'cloudy' => const SceneEffectSpec(kind: SceneEffectKind.clouds, clouds: 5),
      'overcast' => const SceneEffectSpec(kind: SceneEffectKind.clouds, clouds: 9),
      'fog' => SceneEffectSpec(kind: SceneEffectKind.fog, fog: fog),
      'rain' => SceneEffectSpec(kind: SceneEffectKind.rain, density: 0.00035, clouds: 6, fog: fog, wind: 0.18),
      'storm' => SceneEffectSpec(
        kind: SceneEffectKind.rain,
        density: 0.00065,
        clouds: 9,
        fog: fog,
        lightning: true,
        wind: 0.42,
      ),
      'snow' => SceneEffectSpec(kind: SceneEffectKind.snow, density: 0.00022, clouds: 5, fog: fog),
      _ => none,
    };
  }

  int particlesFor(double width, double height) {
    final n = (width * height * density).round();
    return n < kSceneParticleCap ? n : kSceneParticleCap;
  }

  bool get isEmpty => density == 0 && clouds == 0 && !fog;

  Map<String, Object> toWire() => {
    'kind': kind.name,
    'density': density,
    'clouds': clouds,
    'fog': fog,
    'lightning': lightning,
    'wind': wind,
  };

  @override
  bool operator ==(Object other) =>
      other is SceneEffectSpec &&
      other.kind == kind &&
      other.density == density &&
      other.clouds == clouds &&
      other.fog == fog &&
      other.lightning == lightning &&
      other.wind == wind;

  @override
  int get hashCode => Object.hash(kind, density, clouds, fog, lightning, wind);
}
