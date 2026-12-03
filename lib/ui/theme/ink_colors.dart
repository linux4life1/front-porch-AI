// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_palette.dart';

class InkColors {
  InkColors._();

  static Color dim(double alpha) => Colors.black.withValues(alpha: alpha);

  static Color dimOf(BuildContext context, double dark, double light) =>
      AppColors.resolve(context, dim(dark), dim(light));

  static const Color shadow = Color(0x59000000);
  static const Color shadowDeep = Color(0x66000000);

  static const Color onImage = Colors.white;

  static Color nameScrimOf(BuildContext context) => AppColors.resolve(context, Colors.black87, Colors.black54);

  static Color mutedTextOf(BuildContext context, double alpha) =>
      AppColors.resolve(context, Colors.white.withValues(alpha: alpha), Colors.black54);

  static Color rowFillOf(BuildContext context) =>
      AppColors.resolve(context, Colors.white.withValues(alpha: 0.03), Colors.black.withValues(alpha: 0.02));

  static Color rowEdgeOf(BuildContext context) =>
      AppColors.resolve(context, Colors.white.withValues(alpha: 0.05), AppColors.borderOf(context));

  static Color trackOf(BuildContext context, {double dark = 0.1}) => AppColors.resolve(
    context,
    Colors.white.withValues(alpha: dark),
    AppColors.borderOf(context).withValues(alpha: 0.3),
  );

  static Color washOf(BuildContext context, double dark, double light) =>
      AppColors.resolve(context, Colors.white.withValues(alpha: dark), Colors.black.withValues(alpha: light));

  static Color fieldEdgeOf(BuildContext context) =>
      AppColors.resolve(context, Colors.white24, AppColors.borderOf(context));

  static Color disabledFillOf(BuildContext context) => AppColors.resolve(context, Colors.white10, Colors.black12);

  static Color panelOf(BuildContext context) =>
      AppColors.resolve(context, const Color(0xFF1E1E26), AppColors.cardOf(context));

  static Color glassOf(BuildContext context) =>
      AppColors.resolve(context, Colors.white.withValues(alpha: 0.12), AppColors.cardOf(context));
  static Color glassEdgeOf(BuildContext context) =>
      AppColors.resolve(context, Colors.white.withValues(alpha: 0.18), AppColors.borderOf(context));

  static Color faintLineOf(BuildContext context) =>
      AppColors.resolve(context, Colors.white10, Colors.black.withValues(alpha: 0.09));

  static Color lineOf(BuildContext context) =>
      AppColors.resolve(context, Colors.white12, Colors.black.withValues(alpha: 0.11));

  static Color chipWellOf(BuildContext context, {Color dark = Colors.black12}) =>
      AppColors.resolve(context, dark, AppColors.cardOf(context));

  static Color gripOf(BuildContext context) => AppColors.resolve(context, Colors.white24, Colors.black12);

  static Color handleOf(BuildContext context) => AppColors.resolve(context, Colors.white38, Colors.black38);

  static Color outlineOf(BuildContext context) => AppColors.resolve(context, Colors.white24, Colors.black26);

  static Color checkWellOf(BuildContext context) => AppColors.resolve(context, Colors.black54, Colors.black12);
  static Color checkRimOf(BuildContext context) => handleOf(context);

  static Color chipEdgeOf(BuildContext context) => AppColors.resolve(
    context,
    Colors.white.withValues(alpha: 0.06),
    AppColors.borderOf(context).withValues(alpha: 0.6),
  );

  static Color sunkenRowOf(BuildContext context) => AppColors.resolve(
    context,
    Colors.white.withValues(alpha: 0.02),
    AppColors.surfaceContainerOf(context).withValues(alpha: 0.4),
  );

  static Color insetFieldOf(BuildContext context) => AppColors.resolve(context, Colors.black26, Colors.white54);

  static const Color imageScrim = Colors.black54;
  static const Color onImageMuted = Colors.white70;

  static Color faintOf(BuildContext context) =>
      AppColors.resolve(context, Colors.white24, AppPalette.of(context).muted);

  static Color emptyTitleOf(BuildContext context) =>
      AppColors.resolve(context, Colors.white30, AppPalette.of(context).muted);

  static Color ghostOf(BuildContext context) => AppColors.resolve(context, Colors.white12, Colors.black12);

  static Color frostPanelOf(BuildContext context) =>
      AppColors.resolve(context, Colors.white.withValues(alpha: 0.06), AppColors.cardOf(context));
  static Color frostEdgeOf(BuildContext context) =>
      AppColors.resolve(context, Colors.white.withValues(alpha: 0.12), AppColors.borderOf(context));
}
