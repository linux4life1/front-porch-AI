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
import 'package:front_porch_ai/ui/widgets/porch_life_needs_gate.dart';

class NeedsLine extends StatelessWidget {
  const NeedsLine({super.key, required this.chat, this.member});

  final ChatService chat;

  final CharacterCard? member;

  @override
  Widget build(BuildContext context) {
    final allowed = porchLifeAllowsNeedsOf(context);
    final member = this.member;
    final memberId = member == null ? '' : chat.characterIdFor(member);
    final accent = AppColors.porchAmberOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.favorite_border, size: 14, color: allowed ? accent : AppColors.textTertiary(context)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Needs',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: allowed ? AppColors.textPrimary(context) : AppColors.textTertiary(context),
                ),
              ),
            ),
            SizedBox(
              height: 24,
              child: FittedBox(
                child: Switch(
                  value: chat.needsSwitchFor(memberId),
                  activeThumbColor: accent,
                  onChanged: !allowed || chat.isGenerating ? null : (on) => chat.setMemberNeedsEnabled(memberId, on),
                ),
              ),
            ),
          ],
        ),
        if (!allowed) const NeedsOffInPorchLifeNote(),
      ],
    );
  }
}
