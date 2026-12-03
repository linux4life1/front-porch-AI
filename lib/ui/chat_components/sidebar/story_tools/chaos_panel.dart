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
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import '../sidebar_tokens.dart';

class ChaosPanel extends StatelessWidget {
  final ChatService chat;
  final VoidCallback onSpinRequested;

  final CharacterCard? member;

  final Widget? dragHandle;

  const ChaosPanel({super.key, required this.chat, required this.onSpinRequested, this.member, this.dragHandle});

  @override
  Widget build(BuildContext context) {
    final chaos = chat.chaosModeService;
    final freq = chaos.frequency;
    final memberId = member == null ? null : chat.characterIdFor(member!);
    bool enabledOf() => memberId == null ? chaos.chaosModeEnabled : chat.chaosSwitchFor(memberId);
    int pressureOf() => memberId == null ? chaos.chaosPressure : chat.chaosPressureFor(memberId);
    bool pendingOf() => memberId == null ? chaos.hasPendingChaosEvent : chat.chaosHasPendingFor(memberId);
    int cooldownOf() => memberId == null ? chaos.cooldownTurns : chat.chaosCooldownFor(memberId);
    final enabled = enabledOf();
    final pressure = pressureOf();
    final pending = pendingOf();
    final cooldown = cooldownOf();
    final pressureColor = Color.lerp(
      AppColors.chaosCalmOf(context),
      AppColors.chaosHotOf(context),
      (pressure / 100).clamp(0.0, 1.0),
    )!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SidebarSubHeader(
          icon: Icons.casino,
          label: member == null ? 'Chaos Mode' : 'Chaos Mode · ${member!.name}',
          accent: AppColors.chaosAccentOf(context),
          dragHandle: dragHandle,
          trailing: Switch(
            value: enabled,
            onChanged: (v) => memberId == null ? chat.setChaosModeEnabled(v) : chat.setMemberChaosEnabled(memberId, v),
            activeThumbColor: AppColors.chaosAccentOf(context),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
        if (enabled) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(Icons.casino_rounded, size: 12, color: pressureColor),
              const SizedBox(width: 6),
              Text(
                'Pressure: $pressure%',
                style: TextStyle(fontSize: 11, color: pressureColor, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: (pressure / 100).clamp(0.0, 1.0),
              minHeight: 5,
              backgroundColor: AppColors.borderOf(context).withValues(alpha: 0.2),
              valueColor: AlwaysStoppedAnimation<Color>(pressureColor),
            ),
          ),
          const SizedBox(height: 10),
          if (chaos.adultAllowed) ...[
            Row(
              children: [
                const Text('🌶️', style: TextStyle(fontSize: 12)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Include spicy events',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary(context),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                SizedBox(
                  height: 24,
                  child: Switch(
                    value: memberId == null ? chat.chaosNsfwEnabled : chat.chaosNsfwFor(memberId),
                    onChanged: (v) =>
                        memberId == null ? chat.setChaosNsfwEnabled(v) : chat.setMemberChaosNsfw(memberId, v),
                    activeTrackColor: AppColors.porchAmberOf(context),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          GestureDetector(
            onTap: pending ? null : onSpinRequested,
            child: Opacity(
              opacity: pending ? 0.4 : 1.0,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: pending
                        ? [AppColors.surfaceContainerOf(context), AppColors.cardOf(context)]
                        : [AppColors.chaosAccentOf(context), AppColors.chaosAccentDimOf(context)],
                  ),
                  borderRadius: BorderRadius.circular(8),
                  border: pending ? Border.all(color: AppColors.borderOf(context).withValues(alpha: 0.3)) : null,
                  boxShadow: pending
                      ? []
                      : [BoxShadow(color: AppColors.chaosAccentOf(context).withValues(alpha: 0.3), blurRadius: 10)],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(pending ? '⏳' : '🎰', style: const TextStyle(fontSize: 14)),
                    const SizedBox(width: 6),
                    Text(
                      pending ? 'EVENT PENDING' : 'SPIN NOW',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: pending
                            ? AppColors.textTertiary(context)
                            // theme-keep: ink on the chaos gold button.
                            : AppColors.onChaosAccent,
                        letterSpacing: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            cooldown > 0
                ? 'Settling down: no events for $cooldown more '
                      '${cooldown == 1 ? 'message' : 'messages'}.'
                : 'Auto-triggers grow more likely each turn.\n'
                      'Base: ${freq.base}% · +${freq.growth}% per turn · '
                      'cap: 100%',
            style: TextStyle(fontSize: 9, color: AppColors.textTertiary(context), height: 1.5),
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }
}
