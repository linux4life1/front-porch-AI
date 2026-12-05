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

class ChanceTimePalette {
  ChanceTimePalette._();

  static const Color gold = Color(0xFFFFD166);

  static const Color goldDeep = Color(0xFFFFC233);

  static const Color goldPale = Color(0xFFFFF9C4);

  static const Color onGold = Color(0xFF1A1200);

  static const Color backdrop = Color(0xFF0D1117);

  static const Color fortune = Color(0xFF06D6A0);

  static const Color misfortune = Color(0xFFE63946);

  static const Color wildCard = Color(0xFF9B5DE5);

  static const Color calm = Color(0xFF2EC4B6);

  static const Color dread = Color(0xFF28000A);

  static const Color ash = Color(0xFF5A5A5A);
  static const Color ashEmber = Color(0xFF7A2A30);

  static const Color pink = Color(0xFFFF6B9D);
  static const Color blue = Color(0xFF118AB2);

  static const List<Color> segments = [
    misfortune, // red
    Color(0xFFFF9F1C), // orange
    calm, // teal
    wildCard, // purple
    fortune, // green
    pink,
    gold, // amber
    blue,
  ];

  static const List<Color> confetti = [fortune, gold, pink, wildCard, blue];

  static const Color segmentEdge = Colors.black45;
  static const Color pointerEdge = Colors.black54;
}
