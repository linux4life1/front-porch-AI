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

class SidebarTokens {
  SidebarTokens._();

  static const double minWidth = 230;

  static const double maxWidth = 600;

  static double widthFromEnvironment({int defined = const int.fromEnvironment('SIDEBAR_WIDTH', defaultValue: 300)}) {
    if (defined <= 0) return 0;
    return defined.toDouble().clamp(minWidth, maxWidth);
  }

  static const double cardRadius = 12;

  static const double wellRadius = 8;

  static const double sectionGap = 12;

  static const EdgeInsets bodyPadding = EdgeInsets.fromLTRB(12, 0, 12, 12);

  static const EdgeInsets wellPadding = EdgeInsets.all(10);
}

class SidebarSubHeader extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color accent;
  final Widget? trailing;

  final Widget? dragHandle;

  final bool dimmed;

  const SidebarSubHeader({
    super.key,
    required this.icon,
    required this.label,
    required this.accent,
    this.trailing,
    this.dragHandle,
    this.dimmed = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (dragHandle != null) GestureDetector(behavior: HitTestBehavior.opaque, onTap: () {}, child: dragHandle!),
        const SizedBox(width: 6),
        Icon(icon, size: 14, color: dimmed ? AppColors.textTertiary(context) : accent),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: dimmed ? AppColors.textTertiary(context) : AppColors.textPrimary(context),
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

Color groupCharacterColor(int index) => ChatColors.groupMembers[index % ChatColors.groupMembers.length];

bool characterStateAccordionVisible({required bool isLite, required bool isGroup}) => !isLite || isGroup;
