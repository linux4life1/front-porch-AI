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

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/widgets/identity_chip_lists.dart' show pocketsEnabledOf;
import 'package:front_porch_ai/ui/widgets/warm_dialog.dart';

class PocketsGateLine extends StatelessWidget {
  const PocketsGateLine({
    super.key,
    required this.chat,
    required this.characterId,
    required this.characterName,
    this.compact = false,
  });

  final ChatService chat;
  final String characterId;
  final String characterName;

  final bool compact;

  Future<void> _confirmOff(BuildContext context) async {
    final named = characterName.trim();
    final whose = named.isEmpty ? 'your character' : "$named’s";
    final confirmed = await showWarmDialog<bool>(
      context,
      title: named.isEmpty ? 'Turn off Pockets & Wardrobe?' : 'Turn off Pockets & Wardrobe for $named?',
      icon: Icons.inventory_2_outlined,
      destructive: true,
      content: WarmDialogText(
        'There is no catch-up mechanic implemented. If you turn this off, '
        "$whose current inventory and wardrobe will be retained but no "
        'longer tracked — changes in the chat will not be reflected when '
        'you turn it back on. Are you sure you want to do this?',
      ),
      actions: [
        Builder(builder: (ctx) => warmDialogCancel(ctx, label: 'No, keep on', value: false)),
        Builder(
          builder: (ctx) =>
              warmDialogConfirm(ctx, label: 'Yes, turn off', onPressed: () => Navigator.of(ctx).pop(true)),
        ),
      ],
    );
    if (confirmed != true || !context.mounted) return;
    await _write(false);
  }

  Future<void> _write(bool on) async {
    if (chat.isGroupMode) {
      await chat.setMemberPocketsEnabled(characterId, on);
    } else {
      await chat.setPocketsEnabled(on);
    }
  }

  @override
  Widget build(BuildContext context) {
    final allowed = pocketsEnabledOf(context);
    final accent = AppColors.porchTerracottaOf(context);
    final on = chat.pocketsSwitchFor(characterId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.inventory_2_outlined, size: 14, color: allowed ? accent : AppColors.textTertiary(context)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Pockets & Wardrobe',
                style: TextStyle(
                  fontSize: compact ? 11 : 12,
                  fontWeight: FontWeight.w600,
                  color: allowed ? AppColors.textPrimary(context) : AppColors.textTertiary(context),
                ),
              ),
            ),
            SizedBox(
              height: 24,
              child: FittedBox(
                child: Switch(
                  value: on,
                  activeThumbColor: accent,
                  onChanged: !allowed || chat.isGenerating ? null : (val) => val ? _write(true) : _confirmOff(context),
                ),
              ),
            ),
          ],
        ),
        if (!allowed)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              'Pockets & Wardrobe is off in Porch Life. This chat keeps its '
              'own choice for when it comes back.',
              style: TextStyle(fontSize: 11, color: AppColors.textTertiary(context)),
            ),
          )
        else if (!on)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              characterName.trim().isEmpty
                  ? 'Inventory retained, not tracked. Turn it back on to '
                        'follow the story again.'
                  : '$characterName\'s inventory is retained, not tracked. '
                        'Turn it back on to follow the story again.',
              style: TextStyle(fontSize: 11, color: AppColors.textTertiary(context)),
            ),
          ),
      ],
    );
  }
}
