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

class StatusColors {
  StatusColors._();

  static Color dangerOf(BuildContext context) => AppColors.resolve(context, Colors.redAccent, const Color(0xFFB71C1C));

  static Color warningOf(BuildContext context) =>
      AppColors.resolve(context, Colors.orangeAccent, const Color(0xFF9A3412));

  static Color successOf(BuildContext context) =>
      AppColors.resolve(context, Colors.greenAccent, const Color(0xFF1B5E20));

  static Color successFillOf(BuildContext context) =>
      AppColors.resolve(context, Colors.greenAccent.shade700, const Color(0xFF1B5E20));

  static final Color dangerFill = Colors.redAccent.shade700;

  static final Color misspelling = Colors.redAccent.withValues(alpha: 0.6);

  static Color cautionOf(BuildContext context) => AppColors.resolve(context, Colors.orange, const Color(0xFF9A3412));

  static Color progressOf(BuildContext context) =>
      AppColors.resolve(context, const Color(0xFF1DE9B6), const Color(0xFF00695C));

  static Color infoOf(BuildContext context) => AppColors.resolve(context, Colors.tealAccent, const Color(0xFF00695C));

  static const Color onFill = Colors.white;
  static const Color onFillMuted = Colors.white70;

  static const Color alertFill = Colors.redAccent;
  static final Color failFill = Colors.red.shade800;
  static const Color errorToast = Color(0xFFB91C1C);
  static const Color doneFill = Colors.green;

  static const Color warningFill = Colors.orangeAccent;
  static const Color onWarningFill = Colors.black87;

  static Color warningPanelOf(BuildContext context) =>
      AppColors.resolve(context, const Color(0xFF7C2D12), const Color(0xFFFEF3C7));

  static Color dangerWashOf(BuildContext context, double alpha) =>
      AppColors.resolve(context, Colors.redAccent.withValues(alpha: alpha), Colors.red.withValues(alpha: alpha));

  static Color errorPanelOf(BuildContext context) =>
      AppColors.resolve(context, Colors.red.withValues(alpha: 0.1), Colors.red.withValues(alpha: 0.08));

  static Color noticeDangerOf(BuildContext context) =>
      AppColors.resolve(context, const Color(0xFFF2B3A5), const Color(0xFFB71C1C));
  static Color noticeWarnOf(BuildContext context) =>
      AppColors.resolve(context, const Color(0xFFE8CF96), const Color(0xFF92400E));

  static Color warningWashOf(BuildContext context, double alpha) => AppColors.resolve(
    context,
    Colors.orangeAccent.withValues(alpha: alpha),
    const Color(0xFF9A3412).withValues(alpha: alpha),
  );

  static final Color errorFill = Colors.red.shade700;

  static Color climateDangerOf(BuildContext context) =>
      AppColors.resolve(context, const Color(0xFFE0644C), const Color(0xFFB71C1C));
  static Color climateWarnOf(BuildContext context) =>
      AppColors.resolve(context, const Color(0xFFE3B341), const Color(0xFF92400E));
}
