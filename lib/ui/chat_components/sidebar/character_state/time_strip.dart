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

import 'package:front_porch_ai/services/chat/chat.dart' show StoryClock;
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/dialogs/story_calendar_dialog.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

import 'weather_chip.dart';

class TimeStrip extends StatelessWidget {
  final ChatService chat;

  const TimeStrip({super.key, required this.chat});

  @override
  Widget build(BuildContext context) {
    final time = chat.timeService.timeOfDay;
    final day = chat.timeService.dayCount;
    final canNudge =
        StoryClock.isRunning(
          passageOfTimeEnabled: Provider.of<StorageService>(context).realismSettings.passageOfTimeDefault,
        ) &&
        !chat.isGenerating;
    final activeDot = AppColors.timeDayAccentOf(context);

    final timeStyle = TextStyle(fontSize: 12, color: AppColors.textSecondary(context));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            return Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(
                  spacing: 5,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(timeEmoji(time), style: const TextStyle(fontSize: 13)),
                    Text(timeLabel(time), style: timeStyle),
                    Text('·', style: timeStyle),
                    Text(chat.timeService.displayClock, style: timeStyle),
                    if (canNudge)
                      _nudgeChevron(context: context, tooltip: 'Back 30 minutes', icon: Icons.chevron_left, delta: -1),
                    if (canNudge)
                      _nudgeChevron(
                        context: context,
                        tooltip: 'Forward 30 minutes',
                        icon: Icons.chevron_right,
                        delta: 1,
                      ),
                  ],
                ),
                GestureDetector(
                  onTap: () => StoryCalendarDialog.show(context, chatService: chat),
                  child: Text(
                    '${chat.timeService.displayShortDate} · Day $day',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary(context),
                      decoration: TextDecoration.underline,
                      decorationColor: AppColors.borderOf(context),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        if (chat.currentWeather != null) ...[
          const SizedBox(height: 4),
          WeatherChip(chat: chat, fahrenheit: Provider.of<StorageService>(context).realismSettings.weatherFahrenheit),
        ],
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final period in const ['dawn', 'morning', 'late_morning', 'afternoon', 'evening', 'night'])
              Column(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: time == period ? activeDot : AppColors.borderOf(context).withValues(alpha: 0.25),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _timeDotLabel(period),
                    style: TextStyle(fontSize: 8, color: time == period ? activeDot : AppColors.textTertiary(context)),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }

  Widget _nudgeChevron({
    required BuildContext context,
    required String tooltip,
    required IconData icon,
    required int delta,
  }) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: () => chat.nudgeTimePeriod(delta),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Icon(icon, size: 16, color: AppColors.iconSecondary(context)),
        ),
      ),
    );
  }

  static String timeEmoji(String time) {
    switch (time) {
      case 'dawn':
        return '🌅';
      case 'morning':
        return '☀️';
      case 'late_morning':
        return '🌤️';
      case 'afternoon':
        return '☀️';
      case 'evening':
        return '🌇';
      case 'night':
        return '🌙';
      default:
        return '🕐';
    }
  }

  static String timeLabel(String time) {
    switch (time) {
      case 'dawn':
        return 'Dawn';
      case 'morning':
        return 'Morning';
      case 'late_morning':
        return 'Late Morning';
      case 'afternoon':
        return 'Afternoon';
      case 'evening':
        return 'Evening';
      case 'night':
        return 'Night';
      default:
        return time;
    }
  }

  static String _timeDotLabel(String period) {
    switch (period) {
      case 'dawn':
        return 'D';
      case 'morning':
        return 'M';
      case 'late_morning':
        return 'LM';
      case 'afternoon':
        return 'A';
      case 'evening':
        return 'E';
      case 'night':
        return 'N';
      default:
        return '';
    }
  }
}
