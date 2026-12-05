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

import 'dart:math' as math;

import 'package:flutter/material.dart';

const double kSidebarWidth = 250;

const double kSidebarRowChrome = 12 * 4 + 22 + 12 + 4;

const double kSidebarMaxShare = 0.4;

double sidebarWidthFor(BuildContext context, List<String> labels) {
  final style = DefaultTextStyle.of(context).style.copyWith(fontWeight: FontWeight.w600);
  final scaler = MediaQuery.textScalerOf(context);
  var widest = 0.0;
  for (final label in labels) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    widest = math.max(widest, painter.width);
    painter.dispose();
  }
  final cap = math.max(kSidebarWidth, MediaQuery.sizeOf(context).width * kSidebarMaxShare);
  return (widest + kSidebarRowChrome).clamp(kSidebarWidth, cap);
}
