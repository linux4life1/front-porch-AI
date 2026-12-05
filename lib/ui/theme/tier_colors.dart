// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'app_colors.dart';

class TierColors {
  TierColors._();

  static Color tierColor(BuildContext context, int tier) {
    if (tier >= 10) return Colors.deepPurpleAccent;
    if (tier >= 9) return Colors.purpleAccent;
    if (tier >= 8) return Colors.pinkAccent;
    if (tier >= 7) return Colors.pink;
    if (tier >= 6) return Colors.pink.shade200;
    if (tier >= 5) return AppColors.porchAmberOf(context);
    if (tier >= 4) return AppColors.bondHighOf(context);

    if (tier >= 3) {
      return AppColors.resolve(context, Colors.lightBlue, Colors.blue.shade700);
    }
    if (tier >= 2) {
      return AppColors.resolve(context, Colors.blueGrey, Colors.blueGrey.shade700);
    }
    if (tier >= 1) {
      return AppColors.resolve(context, Colors.grey.shade400, Colors.grey.shade700);
    }
    if (tier == 0) {
      return AppColors.textTertiary(context);
    }

    if (tier >= -1) {
      return AppColors.resolve(context, Colors.orangeAccent.shade100, Colors.orange.shade700);
    }
    if (tier >= -2) {
      return AppColors.resolve(context, Colors.redAccent.shade100, Colors.red.shade600);
    }
    if (tier >= -3) return AppColors.negativeAccentOf(context);
    if (tier >= -4) return Colors.red;
    if (tier >= -5) {
      return AppColors.resolve(context, Colors.red.shade900, Colors.red.shade800);
    }
    if (tier >= -6) {
      return AppColors.resolve(context, Colors.brown.shade900, Colors.brown.shade700);
    }
    if (tier >= -7) {
      return AppColors.resolve(context, Colors.deepOrange.shade900, Colors.deepOrange.shade700);
    }
    if (tier >= -8) {
      return AppColors.resolve(context, Colors.amber.shade900, Colors.amber.shade800);
    }
    if (tier >= -9) {
      return AppColors.resolve(context, Colors.orange.shade900, Colors.orange.shade800);
    }
    return AppColors.textPrimary(context);
  }
}
