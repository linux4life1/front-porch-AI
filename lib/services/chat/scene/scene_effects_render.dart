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

library;

import 'dart:math' as math;

import 'scene_effects_sim.dart';
import 'scene_rng.dart';

const List<double> kSceneRainBandWidth = [0.7, 1.0, 1.7];
const List<double> kSceneRainBandLength = [0.65, 1.0, 1.35];
const List<double> kSceneRainBandAlpha = [0.45, 0.8, 1.0];
const double kSceneStreakSpriteHeight = 64;
const List<double> kSceneStreakSpriteWidth = [3, 4, 7];

const double kSceneHeavyRainDensity = 0.0005;
const double kSceneMidSheetDx = 0.23;
const double kSceneMidSheetDy = 0.61;
const double kSceneMidSheetLength = 0.75;
const double kSceneMidSheetAlpha = 0.45;

const double kSceneSplashLife = 0.4;
const int kSceneSplashCap = 48;
const double kSceneSplashRingAlpha = 0.7;

const double kSceneFarSheetDx = 0.5;
const double kSceneFarSheetDy = 0.37;
const double kSceneFarSheetLength = 0.5;
const double kSceneFarSheetWidth = 0.6;
const double kSceneFarSheetAlpha = 0.3;

const double kSceneSplashZone = 14;
const double kSceneSplashAlpha = 0.6;

const double kSceneSnowHaloWidth = 2.4;
const double kSceneSnowHaloAlpha = 0.16;
const double kSceneSnowFarAlpha = 0.3;

const double kSceneCloudBodyAlpha = 0.62;
const double kSceneCloudTopAlpha = 0.32;
const double kSceneCloudTopScale = 0.78;
const double kSceneCloudTopLift = 0.22;

int rainBand(SceneDrop d) => d.a < 0.52 ? 0 : (d.a < 0.68 ? 1 : 2);

double rainGust(double time) => 1 + 0.35 * math.sin(time * 0.37) * math.sin(time * 0.11 + 1);

double rainLit(double flash) => 1 + 0.8 * flashShape(flash);

double rainLean(double wind, double gust) => -math.atan(wind * gust);

typedef SceneSplash = ({double x, double at});

class SceneSplashes {
  final List<SceneSplash> live = [];
  List<double> _lastX = const [];
  List<double> _lastY = const [];

  void observe(List<SceneDrop> drops, double time, double height) {
    if (_lastY.length != drops.length) {
      _lastX = [for (final d in drops) d.x];
      _lastY = [for (final d in drops) d.y];
      return;
    }
    for (var i = 0; i < drops.length; i++) {
      final d = drops[i];
      if (rainBand(d) == 2 && d.y < _lastY[i] && _lastY[i] > height * 0.5) {
        live.add((x: _lastX[i], at: time));
        if (live.length > kSceneSplashCap) live.removeAt(0);
      }
      _lastX[i] = d.x;
      _lastY[i] = d.y;
    }
    live.removeWhere((s) => time - s.at > kSceneSplashLife);
  }

  static double progress(SceneSplash s, double time) {
    final p = (time - s.at) / kSceneSplashLife;
    return p < 0 ? 0 : (p > 1 ? 1 : p);
  }

  static double ringRadius(double p) => 2 + 10 * p;

  static double dropletLift(double p) => 8 * p - 10 * p * p;
}

double cloudBob(double seed, double time) => math.sin(time * 0.1 + seed * math.pi * 2) * 0.01;

double flashShape(double flash) {
  if (flash <= 0) return 0;
  if (flash > 0.72) return 1;
  if (flash > 0.58) return 0.15;
  if (flash > 0.42) return 0.85;
  return flash / 0.42 * 0.6;
}

({List<math.Point<double>> trunk, List<math.Point<double>> branch}) sceneBolt(
  int seed,
  double nextFlashAt,
  double width,
  double height,
) {
  final r = Mulberry32(seed ^ (nextFlashAt * 1000).floor()).next;
  const segments = 9;
  final trunk = <math.Point<double>>[];
  var x = width * (0.15 + r() * 0.7);
  var y = -4.0;
  trunk.add(math.Point(x, y));
  final reach = height * 0.55;
  for (var i = 0; i < segments; i++) {
    y += reach / segments * (0.7 + r() * 0.6);
    x += (r() - 0.5) * width * 0.06;
    trunk.add(math.Point(x, y));
  }
  final branch = <math.Point<double>>[trunk[3]];
  var bx = trunk[3].x;
  var by = trunk[3].y;
  final side = r() < 0.5 ? -1 : 1;
  for (var i = 0; i < 4; i++) {
    by += reach / segments * (0.5 + r() * 0.5);
    bx += side * (0.2 + r() * 0.8) * width * 0.03;
    branch.add(math.Point(bx, by));
  }
  return (trunk: trunk, branch: branch);
}

const double kSceneBoltGlowWidth = 7;
const double kSceneBoltGlowAlpha = 0.35;
const double kSceneBoltCoreWidth = 2;
const double kSceneBoltCoreAlpha = 0.95;
