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

import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/needs_bar.dart';

class MiniTierChip extends StatelessWidget {
  const MiniTierChip({super.key, required this.label, required this.value, required this.color});

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final isNeg = value < 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: (isNeg ? AppColors.negativeAccentOf(context) : color).withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        '$label${value.abs()}',
        style: TextStyle(
          fontSize: 9,
          color: isNeg ? AppColors.negativeAccentOf(context) : color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class MiniNeedChip extends StatelessWidget {
  const MiniNeedChip({super.key, required this.name, required this.value});

  final String name;
  final int value;

  @override
  Widget build(BuildContext context) {
    final tint = NeedsBar.bandColorOf(context, value) ?? AppColors.textSecondary(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
      decoration: BoxDecoration(color: tint.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(3)),
      child: Text('${name[0].toUpperCase()}$value', style: TextStyle(fontSize: 9, color: tint)),
    );
  }
}

Color emotionRingColor(String emotion) => RealismColors.emotionRing(emotion);
