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

class AccentColors {
  AccentColors._();

  static Color amberOf(BuildContext context) => AppColors.resolve(context, Colors.amberAccent, const Color(0xFF92400E));

  static final Color amberWash = Colors.amber.withValues(alpha: 0.08);

  static Color tealOf(BuildContext context) => AppColors.resolve(context, Colors.tealAccent, const Color(0xFF00695C));

  static Color chaosInkOf(BuildContext context) =>
      AppColors.resolve(context, AppColors.chaosAccent, const Color(0xFF92400E));

  static Color emeraldOf(BuildContext context) => AppColors.resolve(context, emeraldFill, const Color(0xFF047857));
  static const Color emeraldFill = Color(0xFF10B981);

  static Color mintOf(BuildContext context) =>
      AppColors.resolve(context, const Color(0xFF3ECF8E), const Color(0xFF047857));

  static Color goldOf(BuildContext context) => AppColors.resolve(context, Colors.amber, const Color(0xFF92400E));
  static Color goldEdgeOf(BuildContext context) => goldOf(context).withValues(alpha: 0.4);

  static final Color goldFill = Colors.amber.shade700;

  static Color loreOf(BuildContext context) => AppColors.resolve(context, loreFill, const Color(0xFF9A3412));
  static const Color loreFill = Colors.orangeAccent;

  static Color kofiOf(BuildContext context) =>
      AppColors.resolve(context, const Color(0xFFFF5E5B), const Color(0xFFB42318));
}
