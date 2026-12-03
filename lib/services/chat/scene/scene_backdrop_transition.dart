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

import 'scene_effects_render.dart' show flashShape;

enum SceneMoveKind { travel, fogRoll, lightningCut }

SceneMoveKind sceneMoveKindFor(String? condition) => switch (condition) {
  'fog' => SceneMoveKind.fogRoll,
  'storm' => SceneMoveKind.lightningCut,
  _ => SceneMoveKind.travel,
};

double sceneMoveDuration(SceneMoveKind kind) => switch (kind) {
  SceneMoveKind.travel => 1.6,
  SceneMoveKind.fogRoll => 2.0,
  SceneMoveKind.lightningCut => 0.9,
};

const double kSceneMoveTitleIn = 0.25;
const double kSceneMoveTitleOut = 0.8;

const double kSceneMoveStillTitle = 1.6;

typedef SceneMoveFrame = ({
  double outAlpha,
  double outScale,
  double outDx,
  double inAlpha,
  double inScale,
  double inDx,
  double sweep,
  double sweepAlpha,
  double cover,
  double flash,
  double dip,
  double title,
});

double _clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

double sceneMoveSpan(double p, double a, double b) => _clamp01((p - a) / (b - a));

double easeOutCubic(double t) => 1 - math.pow(1 - t, 3).toDouble();
double easeInCubic(double t) => t * t * t;
double easeInOutCubic(double t) => t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3).toDouble() / 2;

double sceneMoveTitle(double p) {
  if (p < kSceneMoveTitleIn) {
    return easeOutCubic(sceneMoveSpan(p, 0.1, kSceneMoveTitleIn));
  }
  if (p > kSceneMoveTitleOut) {
    return 1 - easeInCubic(sceneMoveSpan(p, kSceneMoveTitleOut, 1));
  }
  return 1;
}

SceneMoveFrame sceneMoveFrame(SceneMoveKind kind, double p) {
  final t = _clamp01(p);
  final title = sceneMoveTitle(t);
  switch (kind) {
    case SceneMoveKind.travel:
      final out = easeInCubic(sceneMoveSpan(t, 0.15, 0.75));
      final inn = easeOutCubic(sceneMoveSpan(t, 0.2, 0.8));
      final s = sceneMoveSpan(t, 0.25, 0.85);
      return (
        outAlpha: 1 - out,
        outScale: 1 + 0.06 * easeInOutCubic(t),
        outDx: -0.02 * easeInOutCubic(t),
        inAlpha: inn,
        inScale: 1.08 - 0.08 * inn,
        inDx: 0.02 * (1 - inn),
        sweep: t < 0.25 || t > 0.85 ? -1 : s,
        sweepAlpha: 0.35 * math.sin(math.pi * s),
        cover: 0,
        flash: 0,
        dip: 0.2 * math.sin(math.pi * t),
        title: title,
      );
    case SceneMoveKind.fogRoll:
      final closing = easeInOutCubic(sceneMoveSpan(t, 0, 0.45));
      final opening = easeInOutCubic(sceneMoveSpan(t, 0.55, 1));
      final cover = t < 0.5 ? closing : 1 - opening;
      final swapped = t >= 0.5;
      final settle = easeOutCubic(sceneMoveSpan(t, 0.5, 1));
      return (
        outAlpha: swapped ? 0 : 1,
        outScale: 1 + 0.03 * closing,
        outDx: 0,
        inAlpha: swapped ? 1 : 0,
        inScale: 1.04 - 0.04 * settle,
        inDx: 0,
        sweep: -1,
        sweepAlpha: 0,
        cover: cover,
        flash: 0,
        dip: 0,
        title: title,
      );
    case SceneMoveKind.lightningCut:
      final swapped = t >= 0.12;
      final flash = t < 0.6 ? flashShape(1 - t / 0.6) : 0.0;
      final after = swapped ? 0.25 * (1 - sceneMoveSpan(t, 0.12, 0.5)) : 1.0;
      final settle = easeOutCubic(sceneMoveSpan(t, 0.12, 1));
      return (
        outAlpha: after,
        outScale: 1,
        outDx: 0,
        inAlpha: swapped ? 1 : 0,
        inScale: 1.03 - 0.03 * settle,
        inDx: 0,
        sweep: -1,
        sweepAlpha: 0,
        cover: 0,
        flash: flash,
        dip: 0,
        title: title,
      );
  }
}

typedef SceneFogBank = ({bool left, double y, double r});

List<SceneFogBank> sceneFogBanks(double Function() r) => [
  for (var i = 0; i < 6; i++) (left: i.isEven, y: 0.1 + r() * 0.8, r: 0.35 + r() * 0.25),
];

double sceneFogBankX(SceneFogBank bank, double cover) =>
    bank.left ? -bank.r + cover * (0.4 + bank.r) : 1 + bank.r - cover * (0.4 + bank.r);

double sceneFogWash(double cover) => 0.9 * cover * cover;
