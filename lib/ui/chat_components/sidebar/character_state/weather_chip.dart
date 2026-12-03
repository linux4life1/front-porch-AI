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

import 'package:front_porch_ai/services/chat/season_labels.dart';
import 'package:front_porch_ai/services/chat/weather_skins.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

class WeatherChip extends StatelessWidget {
  final ChatService chat;
  final bool fahrenheit;

  const WeatherChip({super.key, required this.chat, required this.fahrenheit});

  @override
  Widget build(BuildContext context) {
    final now = chat.currentSegmentWeather;
    final tomorrow = chat.upcomingWeather;
    if (now == null || tomorrow == null) return const SizedBox.shrink();

    final changing = tomorrow.condition != now.day.condition;
    final climate = chat.activeChatBiome;
    final climateNote = climate.id != 'temperate' ? '\nClimate: ${climate.displayName}' : '';
    return Tooltip(
      message:
          'Now (${now.segment.name}): '
          '${skinnedChipLabel(now, climate, fahrenheit: fahrenheit)}\n'
          'Today: ${skinnedConditionLabel(climate, now.day.condition)} · '
          '${seasonDisplayName(now.day.season, climate.seasonLabels)}\n'
          'Tomorrow: ${skinnedEmoji(climate, tomorrow.condition)} '
          '${skinnedConditionLabel(climate, tomorrow.condition)}'
          '$climateNote\n'
          'Story weather — deterministic for this chat, day, and hour.',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(skinnedEmoji(climate, now.condition), style: const TextStyle(fontSize: 12)),
          const SizedBox(width: 3),
          Text(
            skinnedChipLabel(now, climate, fahrenheit: fahrenheit),
            style: TextStyle(fontSize: 10, color: AppColors.textTertiary(context)),
          ),
          if (changing) ...[
            const SizedBox(width: 4),
            Text('→', style: TextStyle(fontSize: 10, color: AppColors.textTertiary(context))),
            const SizedBox(width: 2),
            Text(skinnedEmoji(climate, tomorrow.condition), style: const TextStyle(fontSize: 11)),
          ],
        ],
      ),
    );
  }
}
