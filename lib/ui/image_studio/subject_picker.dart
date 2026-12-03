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

class SubjectPicker extends StatelessWidget {
  final ImageGenMode selected;

  final String? characterName;

  final List<({String name, String description, String? dbId})> groupCharacters;

  final ValueChanged<ImageGenMode>? onChanged;

  final ValueChanged<int>? onPickGroupMember;

  final VoidCallback? onPickGroupShot;

  final VoidCallback? onChooseCharacter;

  const SubjectPicker({
    super.key,
    required this.selected,
    required this.characterName,
    required this.onChanged,
    this.groupCharacters = const [],
    this.onPickGroupMember,
    this.onPickGroupShot,
    this.onChooseCharacter,
  });

  @override
  Widget build(BuildContext context) {
    final hasGroup = groupCharacters.isNotEmpty;
    final hasCharacter = (characterName ?? '').trim().isNotEmpty;
    final choose = onChanged == null ? null : onChooseCharacter;
    final characterEnabled = onChanged != null && (hasCharacter || hasGroup || choose != null);
    final characterLabel = hasCharacter
        ? characterName!.trim()
        : (hasGroup || choose != null ? 'Character…' : 'Character');

    final options = <(ImageGenMode, String, IconData, bool, VoidCallback?)>[
      (
        ImageGenMode.customPrompt,
        'Freeform',
        Icons.brush,
        onChanged != null,
        onChanged == null ? null : () => onChanged!(ImageGenMode.customPrompt),
      ),
      (
        ImageGenMode.characterPortrait,
        characterLabel,
        Icons.face,
        characterEnabled,
        !characterEnabled
            ? null
            : choose ?? (hasGroup ? () => _showMemberMenu(context) : () => onChanged!(ImageGenMode.characterPortrait)),
      ),
      (
        ImageGenMode.userAvatar,
        'Your persona',
        Icons.person,
        onChanged != null,
        onChanged == null ? null : () => onChanged!(ImageGenMode.userAvatar),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Subject',
          style: TextStyle(color: AppColors.textSecondary(context), fontSize: 11, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: options.map((o) {
            final (mode, label, icon, enabled, onTap) = o;
            final isSel = mode == selected;
            final accent = AppColors.formAccentOf(context);
            return OutlinedButton.icon(
              onPressed: enabled ? onTap : null,
              icon: Icon(icon, size: 16, color: isSel ? accent : AppColors.iconSecondary(context)),
              label: Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: isSel ? AppColors.textPrimary(context) : AppColors.textSecondary(context),
                  fontWeight: isSel ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                side: BorderSide(color: isSel ? accent : AppColors.borderOf(context)),
                backgroundColor: isSel ? AppColors.cardOf(context) : null,
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Future<void> _showMemberMenu(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;
    final pos = RelativeRect.fromRect(
      Rect.fromPoints(
        box.localToGlobal(Offset.zero, ancestor: overlay),
        box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay),
      ),
      Offset.zero & overlay.size,
    );
    final idx = await showMenu<int>(
      context: context,
      position: pos,
      color: AppColors.surfaceContainerOf(context),
      items: [
        PopupMenuItem<int>(
          value: -1,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Group shot — all ${groupCharacters.length}',
                style: TextStyle(color: AppColors.textPrimary(context), fontWeight: FontWeight.w600),
              ),
              Text('results vary by model', style: TextStyle(color: AppColors.textTertiary(context), fontSize: 11)),
            ],
          ),
        ),
        const PopupMenuDivider(),
        for (var i = 0; i < groupCharacters.length; i++)
          PopupMenuItem<int>(
            value: i,
            child: Text(groupCharacters[i].name, style: TextStyle(color: AppColors.textPrimary(context))),
          ),
      ],
    );
    if (idx == null) return;
    if (idx < 0) {
      onPickGroupShot?.call();
    } else {
      onPickGroupMember?.call(idx);
    }
  }
}
