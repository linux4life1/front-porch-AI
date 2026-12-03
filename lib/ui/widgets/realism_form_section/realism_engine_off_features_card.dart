// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/theme/creator_palette.dart';

import 'member_starts_away_row.dart';
import 'realism_optional_features_card.dart';

class RealismEngineOffFeaturesCard extends StatelessWidget {
  const RealismEngineOffFeaturesCard({
    super.key,
    required this.chaosModeEnabled,
    required this.onChaosModeChanged,
    required this.showChaosToggle,
    this.chaosLockedTooltip,
    this.startsAwayEnabled = false,
    this.onStartsAwayChanged,
    this.startsAwayMemberName,
  });

  final bool chaosModeEnabled;
  final ValueChanged<bool> onChaosModeChanged;

  final bool showChaosToggle;
  final String? chaosLockedTooltip;

  final bool startsAwayEnabled;
  final ValueChanged<bool>? onStartsAwayChanged;

  final String? startsAwayMemberName;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.creatorPalette?.card ?? AppColors.cardOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.creatorPalette?.line ?? AppColors.borderOf(context)),
      ),
      child: Column(
        children: [
          if (onStartsAwayChanged != null) ...[
            memberStartsAwayRow(context, startsAwayEnabled, onStartsAwayChanged!, memberName: startsAwayMemberName),
            if (showChaosToggle) const SizedBox(height: 12),
          ],
          if (showChaosToggle)
            realismChaosRow(
              context,
              value: chaosModeEnabled,
              onChanged: onChaosModeChanged,
              lockedTooltip: chaosLockedTooltip,
            ),
        ],
      ),
    );
  }
}
