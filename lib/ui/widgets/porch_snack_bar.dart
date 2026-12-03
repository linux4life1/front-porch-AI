// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'package:front_porch_ai/ui/theme/app_colors.dart';

SnackBar porchSnackBar(BuildContext context, String message) => SnackBar(
  content: Row(
    children: [
      Icon(Icons.check_circle, color: AppColors.porchAmberOf(context), size: 20),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          message,
          style: TextStyle(color: AppColors.textPrimary(context), fontWeight: FontWeight.w600),
        ),
      ),
    ],
  ),
  backgroundColor: AppColors.surfaceContainerOf(context),
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(10),
    side: BorderSide(color: AppColors.borderOf(context)),
  ),
  behavior: SnackBarBehavior.floating,
);
