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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart' show HeatMeter, RelationshipTiers;
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/theme/tier_colors.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';
import 'bond_reads.dart';

class BondBars extends StatelessWidget {
  final ChatService chat;

  final CharacterCard? member;

  const BondBars({super.key, required this.chat, this.member});

  @override
  Widget build(BuildContext context) {
    final member = this.member;
    final memberId = member == null ? '' : chat.characterIdFor(member);
    final reads = member == null ? BondReads.host(chat) : BondReads.member(chat, member);
    final arousalTier = reads.lustTier;

    final lustColor = arousalTier >= 6
        ? AppColors.lustDeepOf(context)
        : arousalTier <= -1
        ? AppColors.frostAccentOf(context)
        : AppColors.lustAccentOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RealismProgressRow(
          label: 'Short-Term Bond',
          value: reads.shortTerm.score,
          tier: reads.shortTerm.tier,
          tierName: reads.shortTerm.tierName,
          color: TierColors.tierColor(context, reads.shortTerm.tier),
          icon: reads.shortTerm.tier < 0 ? Icons.heart_broken : Icons.favorite,
          maxValue: reads.shortTerm.target,
          progress: reads.shortTerm.progress,
          tooltip:
              'Short-term Dynamic: The immediate "tension in the room" or how '
              'they feel about you right now. Evolves quickly based on recent '
              'events.',
        ),
        const SizedBox(height: 8),
        RealismProgressRow(
          label: 'Long-Term Bond',
          value: reads.longTerm.score,
          tier: reads.longTerm.tier,
          tierName: reads.longTerm.tierName,
          color: TierColors.tierColor(context, reads.longTerm.tier),
          icon: reads.longTerm.tier < 0 ? Icons.heart_broken_sharp : Icons.monitor_heart,
          maxValue: reads.longTerm.target,
          progress: reads.longTerm.progress,
          tooltip:
              'Long-term Relationship: Your deep, overarching history '
              'together. Evolves slowly and sets the foundation for your '
              'interactions.',
        ),
        const SizedBox(height: 8),
        TrustBars(shortTerm: reads.trust, longTerm: reads.longTermTrust),
        if (afterglowEnabledOf(context)) ...[
          const SizedBox(height: 8),
          _AfterglowLine(
            chat: chat,
            memberId: memberId,
            on: chat.afterglowSwitchFor(memberId),
          ),
        ],
        if (reads.lustOn) ...[
          SizedBox(height: afterglowEnabledOf(context) ? 4 : 8),
          RealismProgressRow(
            label: 'Lust',
            value: reads.lustLevel,
            tier: arousalTier,
            tierName: reads.lustTierName,
            color: lustColor,
            icon: arousalTier >= 6
                ? Icons.local_fire_department
                : arousalTier <= -1
                ? Icons.ac_unit
                : Icons.favorite_border,
            maxValue: 100,
            progress: (reads.lustLevel.abs() / 100).clamp(0.0, 1.0),
            tooltip:
                'Lust: how much they want it. It shapes how they act, not '
                'when they finish.',
          ),
          if (chat.nsfwService.heatOn) ...[const SizedBox(height: 8), HeatRow(heat: reads.heatLevel)],
          if (reads.refractoryChip.isNotEmpty) ...[const SizedBox(height: 4), RefractoryLine(chip: reads.refractoryChip, soft: reads.refractorySoft)],
        ],
      ],
    );
  }
}

class TrustBars extends StatelessWidget {
  const TrustBars({super.key, required this.shortTerm, required this.longTerm});

  final BondRead shortTerm;
  final BondRead? longTerm;

  @override
  Widget build(BuildContext context) {
    final longTerm = this.longTerm;
    if (longTerm == null) {
      return RealismProgressRow(
        label: 'Trust',
        value: shortTerm.score,
        tier: shortTerm.tier,
        tierName: shortTerm.tierName,
        color: AppColors.trustAccentOf(context),
        icon: shortTerm.score < 0 ? Icons.vpn_key_off : Icons.vpn_key,
        maxValue: shortTerm.target,
        progress: shortTerm.progress,
        tooltip: 'Trust: Paranoia vs absolute faith. Dictates whether the character questions your motives or readily believes you.',
      );
    }
    final rung = RelationshipTiers.trustRungProgress(shortTerm.score);
    final accent = AppColors.porchAmberOf(context);
    final negative = AppColors.negativeAccentOf(context);
    return Column(
      children: [
        RealismProgressRow(
          label: 'Short-Term Trust',
          value: shortTerm.score,
          tier: shortTerm.tier,
          tierName: shortTerm.tierName,
          color: shortTerm.score < 0 ? negative : accent,
          icon: shortTerm.score < 0 ? Icons.vpn_key_off : Icons.vpn_key,
          valueLabel: '${rung.points}/${rung.target}',
          progress: shortTerm.progress,
          tooltip: 'How readily the character believes you in the moment. '
              'The count shows points earned in the current rung.',
        ),
        const SizedBox(height: 8),
        RealismProgressRow(
          label: 'Long-Term Trust',
          value: longTerm.score,
          tier: longTerm.tier,
          tierName: longTerm.tierName,
          color: longTerm.score < 0 ? negative : accent,
          icon: longTerm.score < 0
              ? Icons.lock_outline
              : Icons.verified_user_outlined,
          valueLabel: '${longTerm.score}',
          progress: longTerm.progress,
          tooltip: 'How much trust the character has built over time.',
        ),
      ],
    );
  }
}

class HeatRow extends StatelessWidget {
  const HeatRow({super.key, required this.heat, this.compact = false});

  final int heat;
  final bool compact;

  @override
  Widget build(BuildContext context) => RealismProgressRow(
    label: 'Heat',
    value: heat,
    tier: heat ~/ 10,
    tierName: HeatMeter.tierName(heat),
    color: AppColors.lustDeepOf(context),
    icon: Icons.device_thermostat,
    maxValue: HeatMeter.maxHeat,
    progress: (heat / HeatMeter.maxHeat).clamp(0.0, 1.0),
    fillGradient: [AppColors.porchAmberOf(context), AppColors.lustDeepOf(context)],
    compact: compact,
    tooltip:
        'Heat: how close they are to release. It only builds during '
        'intimate contact, and falls when it stops.',
  );
}

class RefractoryLine extends StatelessWidget {
  const RefractoryLine({super.key, required this.chip, required this.soft});

  final String chip;
  final bool soft;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(soft ? Icons.device_thermostat : Icons.hourglass_bottom, size: 12, color: AppColors.lustAccentOf(context)),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            chip,
            style: TextStyle(fontSize: 11, color: AppColors.lustAccentOf(context)),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _AfterglowLine extends StatelessWidget {
  const _AfterglowLine({required this.chat, required this.memberId, required this.on});

  final ChatService chat;
  final String memberId;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.lustAccentOf(context);
    return Row(
      children: [
        Icon(Icons.local_fire_department, size: 14, color: accent),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            'Afterglow',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textPrimary(context)),
          ),
        ),
        SizedBox(
          height: 24,
          child: FittedBox(
            child: Switch(value: on, activeThumbColor: accent, onChanged: chat.isGenerating ? null : (v) => chat.setMemberAfterglowSwitch(memberId, v)),
          ),
        ),
      ],
    );
  }
}
