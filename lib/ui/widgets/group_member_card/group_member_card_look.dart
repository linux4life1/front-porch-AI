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
import 'package:front_porch_ai/database/database.dart' hide AvatarImage, World;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/ui/dialogs/dialogs.dart' show showPocketItemDialog;
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/theme/group_member_card_palette.dart';
import 'package:front_porch_ai/ui/theme/tier_colors.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';
import 'package:front_porch_ai/ui/chat_components/mood/mood_look.dart';
import 'package:front_porch_ai/ui/chat_components/sidebar/character_state/character_state.dart';

class GroupMemberCardLook {
  const GroupMemberCardLook({
    required this.character,
    required this.onOpenObjectives,
    required this.chat,
    required this.isRealism,
    required this.affection,
    required this.longTerm,
    required this.trust,
    required this.arousal,
    required this.fixation,
    required this.fixationLife,
    required this.needs,
    this.moodLook = MoodLook.off,
    required this.topNeeds,
    required this.ambitions,
    required this.memberObjectives,
    required this.bondTier,
    required this.bondName,
    required this.bondColor,
    required this.longTermTier,
    required this.longTermName,
    required this.trustTier,
    required this.trustName,
    required this.trustColor,
    required this.lustOn,
    required this.refractory,
    required this.arousalTier,
    required this.arousalName,
    required this.arousalColor,
    required this.isDirector,
  });

  final CharacterCard character;
  final VoidCallback? onOpenObjectives;
  final ChatService chat;
  final bool isRealism;
  final int affection;
  final int longTerm;
  final int trust;
  final int arousal;
  final String? fixation;
  final int? fixationLife;
  final Map<String, int> needs;

  final MoodLook moodLook;
  final List<(String, int)> topNeeds;
  final List<({String text, int progress})> ambitions;
  final List<Objective> memberObjectives;
  final int bondTier;
  final String bondName;
  final Color bondColor;
  final int longTermTier;
  final String longTermName;
  final int trustTier;
  final String trustName;
  final Color trustColor;
  final bool lustOn;

  final ({String chip, bool soft, int minutes})? refractory;
  final int arousalTier;
  final String arousalName;
  final Color arousalColor;
  final bool isDirector;

  List<Widget> expandedChildren(BuildContext context) => [
    if (isRealism) ..._realismRows(context),
    ..._ambitionsAndPockets(context),
    if (chat.objectivesActive) ..._objectivesRow(),
  ];

  List<Widget> _realismRows(BuildContext context) {
    final fixation = this.fixation;
    return [
      const SizedBox(height: 8),
      if (isDirector) ...[
        Tooltip(
          message: 'Held while you direct',
          child: Row(
            children: [
              Icon(Icons.pause_circle_outline, size: 12, color: GroupMemberCardPalette.directorPaused),
              const SizedBox(width: 6),
              Text(
                'Feelings toward you held',
                style: TextStyle(fontSize: 11, color: GroupMemberCardPalette.directorPaused),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],

      RealismProgressRow(
        label: 'Short-Term Bond',
        value: affection,
        tier: bondTier,
        tierName: bondName,
        color: bondColor,
        progress: RelationshipService.bondScalePercent(affection),
        icon: affection < 0 ? Icons.heart_broken : Icons.favorite,
      ),
      const SizedBox(height: 8),

      RealismProgressRow(
        label: 'Long-Term Bond',
        value: longTerm,
        tier: longTermTier,
        tierName: longTermName,
        progress: RelationshipService.bondScalePercent(longTerm),
        color: TierColors.tierColor(context, longTermTier),
        icon: longTerm < 0 ? Icons.heart_broken_sharp : Icons.monitor_heart,
      ),
      const SizedBox(height: 8),

      RealismProgressRow(
        label: 'Trust',
        value: trust,
        progress: RelationshipService.trustScalePercent(trust),
        tier: trustTier,
        tierName: trustName,
        color: trustColor,
        icon: trust < 0 ? Icons.vpn_key_off : Icons.vpn_key,
        maxValue: 100,
      ),
      const SizedBox(height: 8),

      if (lustOn) ...[
        RealismProgressRow(
          label: 'Lust',
          value: arousal,
          tier: arousalTier,
          tierName: arousalName,
          color: arousalColor,
          icon: arousalTier >= 6
              ? Icons.local_fire_department
              : arousalTier <= -1
              ? Icons.ac_unit
              : Icons.favorite_border,
          maxValue: 100,
        ),
        if (chat.nsfwService.heatOn) ...[
          const SizedBox(height: 8),
          HeatRow(heat: chat.entryDoor.reads.getHeatForGroupCharacter(character)),
        ],
        if (refractory case final r? when r.chip.isNotEmpty) ...[
          const SizedBox(height: 4),
          RefractoryLine(chip: r.chip, soft: r.soft),
        ],
        const SizedBox(height: 8),
      ],

      if (fixation != null && fixation.isNotEmpty)
        FixationChip(topic: fixation, lifespan: fixationLife, compact: false),

      if (needs.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text('Needs', style: TextStyle(fontSize: 11, color: AppColors.textSecondary(context))),
        NeedsGrid(
          needs: needs,
          mini: false,
          crossAxisCount: 2,
          pulseInTrouble: moodLook.portraitOn,
          enjoysLowHygiene: character.frontPorchExtensions?.enjoysLowHygiene ?? false,
        ),
      ],
    ];
  }

  List<Widget> _ambitionsAndPockets(BuildContext context) {
    return [
      if (chat.objectivesActive && ambitions.isNotEmpty) ...[
        const SizedBox(height: 8),
        AmbitionsRow(ambitions: ambitions, steps: AmbitionService.activeStepsFrom(memberObjectives)),
      ],

      Builder(
        builder: (context) {
          final id = chat.characterIdFor(character);
          final live = chat.pocketsEnabledFor(id);
          return Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PocketsGateLine(chat: chat, characterId: id, characterName: character.name, compact: true),
                if (live) ...[
                  const SizedBox(height: 4),
                  PocketsRow(
                    pockets: chat.pocketsFor(id) ?? Pockets(),
                    day: chat.storyDayCount,
                    onRemove: ({required section, required index}) =>
                        chat.removePocketItem(id, section: section, index: index),
                    onAdd: ({section}) async {
                      final add = await showPocketItemDialog(
                        context,
                        characterName: character.name,
                        initialSection: section ?? PocketSection.carrying,
                      );
                      if (add == null) return;
                      await chat.addPocketItem(
                        id,
                        section: add.section,
                        name: add.name,
                        gift: add.gift,
                        correction: add.correction,
                      );
                    },
                  ),
                ],
              ],
            ),
          );
        },
      ),
    ];
  }

  List<Widget> _objectivesRow() {
    return [
      if (onOpenObjectives != null) ...[
        const SizedBox(height: 6),
        Row(
          children: [
            const Icon(Icons.flag, size: 13, color: AppColors.taskAccent),
            const SizedBox(width: 4),
            Text(
              '${memberObjectives.where((o) => o.active).length} active objectives',
              style: const TextStyle(fontSize: 11, color: AppColors.taskAccent),
            ),
            const Spacer(),
            TextButton(
              onPressed: onOpenObjectives,
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2)),
              child: const Text('Manage', style: TextStyle(fontSize: 11)),
            ),
          ],
        ),
      ],
    ];
  }

  List<Widget> compactChildren(BuildContext context) {
    final fixation = this.fixation;
    return [
      const SizedBox(height: 6),
      if (isRealism && fixation != null && fixation.isNotEmpty)
        Row(
          children: [
            const Spacer(),
            FixationChip(topic: fixation, lifespan: fixationLife, compact: true),
          ],
        ),
      if (isRealism) ...[
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 2,
          children: [
            MiniTierChip(label: 'B', value: affection, color: bondColor),
            MiniTierChip(label: 'T', value: trust, color: trustColor),
            if (lustOn) MiniTierChip(label: 'L', value: arousal, color: arousalColor),
            if (topNeeds.isNotEmpty) ...topNeeds.map((n) => MiniNeedChip(name: n.$1, value: n.$2)),
          ],
        ),
      ],
      if (!isRealism)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            'Realism off — turn it on with the Realism switch above',
            style: TextStyle(fontSize: 9, color: AppColors.textTertiary(context), fontStyle: FontStyle.italic),
          ),
        ),

      if (onOpenObjectives != null) ...[
        const SizedBox(height: 3),
        Builder(
          builder: (ctx) {
            final count = chat.getObjectivesForGroupCharacter(character).where((o) => o.active).length;
            if (count == 0) return const SizedBox.shrink();
            return Row(
              children: [
                const Icon(Icons.flag, size: 11, color: AppColors.taskAccent),
                const SizedBox(width: 3),
                Text('$count obj', style: const TextStyle(fontSize: 9, color: AppColors.taskAccent)),
                const Spacer(),
                GestureDetector(
                  onTap: onOpenObjectives,
                  child: const Text(
                    'edit',
                    style: TextStyle(fontSize: 9, color: AppColors.taskAccent, decoration: TextDecoration.underline),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    ];
  }
}
