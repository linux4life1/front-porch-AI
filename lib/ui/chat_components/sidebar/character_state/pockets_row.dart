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

import 'package:front_porch_ai/services/chat/chat.dart' show PocketItem, PocketSection, Pockets;
import 'package:front_porch_ai/ui/theme/app_colors.dart';

class PocketsRow extends StatelessWidget {
  final Pockets pockets;

  final int day;

  final void Function({required PocketSection section, required int index})? onRemove;

  final void Function({PocketSection? section})? onAdd;

  const PocketsRow({super.key, required this.pockets, required this.day, this.onRemove, this.onAdd});

  @override
  Widget build(BuildContext context) {
    final aside = [for (final e in pockets.setAsideOn(day)) e.item];
    if (pockets.worn.isEmpty && pockets.carrying.isEmpty && aside.isEmpty && onAdd == null) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Pockets & Wardrobe', style: TextStyle(fontSize: 11, color: AppColors.textSecondary(context))),
            if (onAdd != null)
              InkWell(
                onTap: () => onAdd!(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  child: Icon(Icons.add_circle_outline, size: 13, color: AppColors.porchAmberOf(context)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        if (pockets.worn.isNotEmpty || onAdd != null)
          _group(
            context,
            'Wearing',
            pockets.worn,
            section: PocketSection.worn,
            emptyAction: pockets.worn.isEmpty && onAdd != null ? 'Put clothes on' : null,
          ),
        if (pockets.carrying.isNotEmpty) _group(context, 'Carrying', pockets.carrying, section: PocketSection.carrying),
        if (aside.isNotEmpty) _group(context, 'Set aside', aside, section: PocketSection.setAside, dimmed: true),
      ],
    );
  }

  Widget _group(
    BuildContext context,
    String label,
    List<PocketItem> items, {
    required PocketSection section,
    bool dimmed = false,
    String? emptyAction,
  }) {
    final amber = AppColors.porchAmberOf(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 9,
              letterSpacing: 0.8,
              fontWeight: FontWeight.w600,
              color: AppColors.textTertiary(context),
            ),
          ),
          const SizedBox(height: 3),
          Wrap(
            spacing: 6,
            runSpacing: 5,
            children: [
              if (items.isEmpty && emptyAction != null)
                InkWell(
                  onTap: () => onAdd!(section: section),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: amber.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: amber.withValues(alpha: 0.30)),
                    ),
                    child: Text(emptyAction, style: TextStyle(fontSize: 10.5, color: amber)),
                  ),
                ),
              for (var i = 0; i < items.length; i++)
                Container(
                  padding: const EdgeInsets.only(left: 8, right: 4, top: 2, bottom: 2),
                  decoration: BoxDecoration(
                    color: amber.withValues(alpha: dimmed ? 0.04 : 0.10),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: amber.withValues(alpha: dimmed ? 0.15 : 0.30)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          items[i].display,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: dimmed ? AppColors.textSecondary(context) : AppColors.textPrimary(context),
                          ),
                        ),
                      ),
                      if (onRemove != null)
                        InkWell(
                          onTap: () => onRemove!(section: section, index: i),
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: Icon(Icons.close, size: 11, color: AppColors.textTertiary(context)),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
