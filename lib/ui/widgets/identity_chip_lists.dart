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
import 'package:provider/provider.dart';

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/theme/creator_palette.dart';
import 'package:front_porch_ai/ui/widgets/chip_list_editor.dart';
import 'package:front_porch_ai/ui/widgets/plan_lines_editor.dart';
import 'package:front_porch_ai/ui/widgets/birthday_row.dart';
import 'package:front_porch_ai/ui/widgets/wardrobe_chip_section.dart';
import 'package:front_porch_ai/ui/widgets/work_row.dart';

bool adultThemesEnabledOf(BuildContext context) {
  try {
    return Provider.of<StorageService>(context, listen: false).realismSettings.adultThemesEnabled;
  } catch (_) {
    return false;
  }
}

bool afterglowEnabledOf(BuildContext context) {
  try {
    return Provider.of<StorageService>(context, listen: false).realismSettings.afterglowEnabled;
  } catch (_) {
    return false;
  }
}

bool realismAllowedOf(BuildContext context) {
  try {
    return Provider.of<StorageService>(context).realismSettings.realismAllowed;
  } catch (e) {
    debugPrint('[Realism] no storage in scope, reading Porch Life as on: $e');
    return true;
  }
}

bool plannerEnabledOf(BuildContext context) {
  try {
    return Provider.of<StorageService>(context).realismSettings.plannerEnabled;
  } catch (_) {
    return false;
  }
}

bool pocketsEnabledOf(BuildContext context) {
  try {
    return Provider.of<StorageService>(context).realismSettings.pocketsEnabled;
  } catch (e) {
    debugPrint('[Pockets] no storage in scope, reading Porch Life as on: $e');
    return true;
  }
}

DateTime? storyDateOf(BuildContext context) {
  try {
    return Provider.of<ChatService>(context, listen: false).timeService.clock;
  } catch (_) {
    return null;
  }
}

class IdentityChipLists extends StatelessWidget {
  const IdentityChipLists({
    super.key,
    this.ambitions,
    this.onAmbitionsChanged,
    this.traitKitEditor,
    this.planLines,
    this.onPlanLinesChanged,
    this.occupation,
    this.onOccupationChanged,
    this.occupationBrief,
    this.onOccupationBriefChanged,
    this.hours,
    this.onHoursChanged,
    this.workDays,
    this.onWorkDaysChanged,
    this.birthday,
    this.onBirthdayChanged,
    this.birthdayAgeAsOf,
    this.likes,
    this.onLikesChanged,
    this.dislikes,
    this.onDislikesChanged,
    this.intimateInto,
    this.onIntimateIntoChanged,
    this.intimateNotInto,
    this.onIntimateNotIntoChanged,
    this.showIntimate = false,
    this.worn,
    this.onWornChanged,
    this.carrying,
    this.onCarryingChanged,
    this.pocketsEnabled,
    this.onPocketsEnabledChanged,
    this.wardrobeNotice,
  });

  final List<String>? ambitions;
  final ValueChanged<List<String>>? onAmbitionsChanged;

  final Widget? traitKitEditor;

  final List<String>? planLines;
  final ValueChanged<List<String>>? onPlanLinesChanged;

  final String? occupation;
  final ValueChanged<String>? onOccupationChanged;
  final String? occupationBrief;
  final ValueChanged<String>? onOccupationBriefChanged;
  final String? hours;
  final ValueChanged<String>? onHoursChanged;
  final List<int>? workDays;
  final ValueChanged<List<int>>? onWorkDaysChanged;

  final String? birthday;
  final ValueChanged<String>? onBirthdayChanged;
  final DateTime? birthdayAgeAsOf;

  final List<String>? likes;
  final ValueChanged<List<String>>? onLikesChanged;
  final List<String>? dislikes;
  final ValueChanged<List<String>>? onDislikesChanged;

  final List<String>? intimateInto;
  final ValueChanged<List<String>>? onIntimateIntoChanged;
  final List<String>? intimateNotInto;
  final ValueChanged<List<String>>? onIntimateNotIntoChanged;
  final bool showIntimate;

  final List<String>? worn;
  final ValueChanged<List<String>>? onWornChanged;
  final List<String>? carrying;
  final ValueChanged<List<String>>? onCarryingChanged;

  final bool? pocketsEnabled;
  final ValueChanged<bool>? onPocketsEnabledChanged;

  final Widget? wardrobeNotice;

  static Widget _header(IconData icon, String text, Color color) => Row(
    children: [
      Icon(icon, size: 18, color: color),
      const SizedBox(width: 8),
      Text(
        text,
        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: color),
      ),
    ],
  );

  Widget _card(BuildContext context, Widget child) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: context.creatorPalette?.card ?? AppColors.cardOf(context),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: context.creatorPalette?.line ?? AppColors.borderOf(context)),
    ),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final hasAmbitions = ambitions != null && onAmbitionsChanged != null;
    final hasPlanLines = plannerEnabledOf(context) && planLines != null && onPlanLinesChanged != null;
    final hasWork =
        occupation != null &&
        onOccupationChanged != null &&
        occupationBrief != null &&
        onOccupationBriefChanged != null &&
        hours != null &&
        onHoursChanged != null;
    final hasTastes = likes != null && onLikesChanged != null && dislikes != null && onDislikesChanged != null;
    final hasIntimate =
        showIntimate &&
        intimateInto != null &&
        onIntimateIntoChanged != null &&
        intimateNotInto != null &&
        onIntimateNotIntoChanged != null;

    final hasWardrobe = worn != null && onWornChanged != null && carrying != null && onCarryingChanged != null;
    final hasBirthday = birthday != null && onBirthdayChanged != null;

    if (!hasAmbitions &&
        traitKitEditor == null &&
        !hasPlanLines &&
        !hasWork &&
        !hasBirthday &&
        !hasTastes &&
        !hasIntimate &&
        !hasWardrobe) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasAmbitions) ...[
          _header(Icons.flag, 'Ambitions', AppColors.taskAccent),
          const SizedBox(height: 12),
          _card(
            context,
            ChipListEditor(
              label: 'Long-term goals',
              accent: true,
              values: ambitions!,
              onChanged: onAmbitionsChanged!,
              hintText: 'e.g. open a bakery',
              helper:
                  'What this character is working toward across the whole '
                  'story. They colour how the character steers a scene, and '
                  'they inch forward when objectives complete. Not a to-do '
                  'list — quests live in the chat sidebar.',
            ),
          ),
          const SizedBox(height: 20),
        ],

        if (traitKitEditor != null) ...[
          _header(Icons.auto_awesome, 'Boons & Bogies', AppColors.taskAccent),
          const SizedBox(height: 12),
          _card(context, traitKitEditor!),
          const SizedBox(height: 20),
        ],

        if (hasPlanLines) ...[
          PlanLinesEditor(enabled: true, values: planLines!, onChanged: onPlanLinesChanged!),
          const SizedBox(height: 20),
        ],

        if (hasWork) ...[
          _header(Icons.work_outline, 'Work', AppColors.taskAccent),
          const SizedBox(height: 12),
          _card(
            context,
            WorkRow(
              occupation: occupation!,
              occupationBrief: occupationBrief!,
              hours: hours!,
              workDays: workDays,
              onOccupationChanged: onOccupationChanged!,
              onOccupationBriefChanged: onOccupationBriefChanged!,
              onHoursChanged: onHoursChanged!,
              onWorkDaysChanged: onWorkDaysChanged,
            ),
          ),
          const SizedBox(height: 20),
        ],

        if (hasBirthday) ...[
          _header(Icons.cake_outlined, 'Birthday', context.creatorPalette?.amber ?? AppColors.formAccentOf(context)),
          const SizedBox(height: 12),
          _card(context, BirthdayRow(iso: birthday!, onChanged: onBirthdayChanged!, ageAsOf: birthdayAgeAsOf)),
          const SizedBox(height: 20),
        ],

        if (hasTastes) ...[
          _header(
            Icons.favorite_outline,
            'Likes & Dislikes',
            context.creatorPalette?.amber ?? AppColors.formAccentOf(context),
          ),
          const SizedBox(height: 12),
          _card(
            context,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ChipListEditor(
                  label: 'Drawn to',
                  values: likes!,
                  onChanged: onLikesChanged!,
                  hintText: 'e.g. thunderstorms',
                  helper:
                      'Small, specific things this character warms to. They '
                      'colour how they react — and, with the Realism Engine on, '
                      'which way a moment moves them. A chase or struggle they '
                      'are drawn to can raise bond and desire instead of '
                      'reading as rejection.',
                ),
                const SizedBox(height: 16),
                ChipListEditor(
                  label: 'Put off by',
                  values: dislikes!,
                  onChanged: onDislikesChanged!,
                  hintText: 'e.g. being interrupted',
                  helper:
                      'What makes this character bristle. Phrases, not '
                      'paragraphs — one thing per chip reads best in a scene.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],

        if (hasWardrobe && wardrobeNotice != null) ...[wardrobeNotice!, const SizedBox(height: 14)],
        if (hasWardrobe)
          WardrobeChipSection(
            worn: worn!,
            onWornChanged: onWornChanged!,
            carrying: carrying!,
            onCarryingChanged: onCarryingChanged!,
            pocketsEnabled: pocketsEnabled,
            onPocketsEnabledChanged: onPocketsEnabledChanged,
          ),

        if (hasIntimate) ...[
          _header(Icons.nightlight_round, 'Intimate preferences', AppColors.lustAccent),
          const SizedBox(height: 12),
          _card(
            context,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Suggestive tastes for 18+ scenes. Hidden unless 18+ is on. '
                  'With the engine on these own the sign: pinning, struggle, or '
                  'being fled from that they warm to raises desire (and can '
                  'raise bond), not humiliation.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.35,
                    color: context.creatorPalette?.prose ?? AppColors.textSecondary(context),
                  ),
                ),
                const SizedBox(height: 14),
                ChipListEditor(
                  label: 'Warms to',
                  values: intimateInto!,
                  onChanged: onIntimateIntoChanged!,
                  hintText: 'e.g. slow mornings',
                ),
                const SizedBox(height: 16),
                ChipListEditor(
                  label: 'Not interested in',
                  values: intimateNotInto!,
                  onChanged: onIntimateNotIntoChanged!,
                  hintText: 'e.g. an audience',
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
      ],
    );
  }
}
