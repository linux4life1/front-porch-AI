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
import 'dart:typed_data';

import 'scene_rng.dart';

const int kSceneMistWidth = 192;
const int kSceneMistHeight = 96;

const int kSceneMistLayers = 2;

const List<int> kSceneMistCellsX = [4, 8];
const List<int> kSceneMistCellsY = [4, 7];

const List<double> kSceneMistShare = [0.2, 0.3];

const double kSceneMistSpan = 1.5;

const List<double> kSceneMistSpeed = [0.008, 0.02];

const List<double> kSceneMistGround = [0.18, 0.3];

const List<double> kSceneMistFrom = [0.42, 0.5];
const List<double> kSceneMistFull = [0.78, 0.85];

const int _octaves = 5;
const int _lattice = 256;

Float64List sceneMist(int seed, int layer) {
  final r = Mulberry32((seed ^ (0x9E3779B9 * (layer + 1))) & 0xFFFFFFFF);
  final lat = Float64List(_lattice * _lattice);
  for (var i = 0; i < lat.length; i++) {
    lat[i] = r.next();
  }
  final cellsX = kSceneMistCellsX[layer];
  final cellsY = kSceneMistCellsY[layer];
  final from = kSceneMistFrom[layer];
  final span = kSceneMistFull[layer] - from;
  final ground = kSceneMistGround[layer];
  final out = Float64List(kSceneMistWidth * kSceneMistHeight);
  for (var y = 0; y < kSceneMistHeight; y++) {
    final v = (y + 0.5) / kSceneMistHeight;
    final lift = ground * v * v;
    for (var x = 0; x < kSceneMistWidth; x++) {
      final u = (x + 0.5) / kSceneMistWidth;
      var sum = 0.0;
      var amp = 0.5;
      var norm = 0.0;
      var period = cellsX;
      for (var o = 0; o < _octaves; o++) {
        sum += amp * _noise(lat, u * period, v * cellsY * (1 << o), period);
        norm += amp;
        amp *= 0.5;
        period *= 2;
      }
      final t = ((sum / norm + lift - from) / span).clamp(0.0, 1.0);
      out[y * kSceneMistWidth + x] = t * t * (3 - 2 * t);
    }
  }
  return out;
}

double _noise(Float64List lat, double x, double y, int period) {
  final xi = x.floor();
  final yi = y.floor();
  final fx = x - xi;
  final fy = y - yi;
  final i0 = xi % period;
  final i1 = (xi + 1) % period;
  final j0 = (yi % _lattice) * _lattice;
  final j1 = ((yi + 1) % _lattice) * _lattice;
  final u = fx * fx * (3 - 2 * fx);
  final w = fy * fy * (3 - 2 * fy);
  final top = lat[j0 + i0] + (lat[j0 + i1] - lat[j0 + i0]) * u;
  final bottom = lat[j1 + i0] + (lat[j1 + i1] - lat[j1 + i0]) * u;
  return top + (bottom - top) * w;
}

double mistBreath(int layer, double time) => 0.8 + 0.2 * math.sin(time * 0.21 + layer * 2.1);

double mistShift(int layer, double time, double width) =>
    (time * kSceneMistSpeed[layer] * width) % (width * kSceneMistSpan);
