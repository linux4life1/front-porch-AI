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
import 'package:front_porch_ai/ui/theme/app_colors.dart';

class RealismProgressRow extends StatelessWidget {
  final String label;
  final int value;
  final int tier;
  final String tierName;
  final Color color;
  final IconData icon;
  final int maxValue;
  final String? valueLabel;
  final String? tooltip;
  final bool compact;

  final double? progress;

  final List<Color>? fillGradient;

  const RealismProgressRow({
    super.key,
    required this.label,
    required this.value,
    required this.tier,
    required this.tierName,
    required this.color,
    required this.icon,
    this.maxValue = 300,
    this.valueLabel,
    this.tooltip,
    this.compact = false,
    this.progress,
    this.fillGradient,
  });

  @override
  Widget build(BuildContext context) {
    final isNegative = value < 0;
    final displayColor = isNegative ? AppColors.negativeAccentOf(context) : color;
    final absVal = value.abs();
    final target = maxValue;
    final norm = (progress ?? ((value + maxValue) / (maxValue * 2.0))).clamp(0.0, 1.0);

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(icon, size: compact ? 11 : 13, color: displayColor),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                '$label: $tierName',
                style: TextStyle(fontSize: compact ? 10 : 12, fontWeight: FontWeight.w600, color: displayColor),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (!compact) ...[const SizedBox(width: 6), Text(valueLabel ?? '$absVal/$target', style: TextStyle(fontSize: 10, color: AppColors.textTertiary(context)))],
          ],
        ),
        const SizedBox(height: 3),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: fillGradient == null
              ? LinearProgressIndicator(
                  value: norm,
                  minHeight: compact ? 3 : 5,
                  backgroundColor: AppColors.borderOf(context).withValues(alpha: 0.35),
                  valueColor: AlwaysStoppedAnimation<Color>(displayColor),
                )
              : Container(
                  height: compact ? 3 : 5,
                  color: AppColors.borderOf(context).withValues(alpha: 0.35),
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: norm,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(gradient: LinearGradient(colors: fillGradient!)),
                    ),
                  ),
                ),
        ),
      ],
    );

    final hinted = Tooltip(
      message: tooltip ??
          (label.toLowerCase().contains('bond')
              ? 'Bond: Current relationship strength.'
              : (label.toLowerCase().contains('trust')
                    ? 'Trust: How much the character believes and relies on you.'
                    : 'Arousal: Physical/sexual tension level.')),
      preferBelow: false,
      constraints: const BoxConstraints(maxWidth: 260),
      textAlign: TextAlign.start,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        border: Border.all(color: AppColors.borderOf(context)),
        borderRadius: BorderRadius.circular(6),
      ),
      textStyle: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: AppColors.textPrimary(context), fontSize: 12, height: 1.4,
      ),
      child: content,
    );
    return compact ? hinted : Padding(padding: const EdgeInsets.only(bottom: 2), child: hinted);
  }
}
