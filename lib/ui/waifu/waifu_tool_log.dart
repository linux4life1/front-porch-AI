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

import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

class WaifuToolLog extends StatelessWidget {
  const WaifuToolLog({super.key, required this.chips});

  final List<WaifuToolChip> chips;

  @override
  Widget build(BuildContext context) {
    if (chips.isEmpty) return const SizedBox.shrink();
    Widget row(int i) => Padding(
      key: Key('waifu-tool-row-$i'),
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: _WaifuToolRow(chip: chips[i], index: i),
    );
    final entries = <Widget>[];
    for (int i = 0; i < chips.length;) {
      final start = i;
      while (i < chips.length && chips[i].ok && !chips[i].pending) {
        i++;
      }
      if (start == i) {
        entries.add(row(i++));
        continue;
      }
      if (i == start + 1) {
        entries.add(row(start));
        continue;
      }
      entries.add(
        ExpansionTile(
          key: ValueKey('completed-$start'),
          dense: true,
          minTileHeight: 36,
          tilePadding: const EdgeInsets.symmetric(horizontal: 8),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 8, 6),
          leading: Icon(Icons.check_circle_outline, size: 16, color: AppColors.verifiedAccentOf(context)),
          title: Text('${i - start} completed calls', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          children: [for (int j = start; j < i; j++) row(j)],
        ),
      );
    }
    return Container(
      key: const Key('waifu-tool-log'),
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.cardOf(context).withValues(alpha: .52),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.frostAccentOf(context).withValues(alpha: .28)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: entries),
      ),
    );
  }
}

class _WaifuToolRow extends StatelessWidget {
  const _WaifuToolRow({required this.chip, required this.index});

  final WaifuToolChip chip;
  final int index;

  @override
  Widget build(BuildContext context) {
    final amber = AppColors.porchAmberOf(context);
    final fail = AppColors.negativeAccentOf(context);
    final pending = chip.pending;
    final mark = pending
        ? SizedBox(
            key: Key('waifu-tool-pending-$index'),
            width: 10,
            height: 10,
            child: CircularProgressIndicator(strokeWidth: 1.6, color: amber),
          )
        : Icon(
            chip.ok ? Icons.check_rounded : Icons.close_rounded,
            key: Key('waifu-tool-${chip.ok ? 'ok' : 'fail'}-$index'),
            size: 14,
            color: chip.ok ? amber : fail,
          );
    return Row(
      children: [
        Semantics(
          label: pending
              ? 'running'
              : chip.ok
              ? 'done'
              : 'failed',
          child: SizedBox(width: 14, height: 14, child: Center(child: mark)),
        ),
        const SizedBox(width: 8),
        Text(
          chip.name,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            fontStyle: pending ? FontStyle.italic : FontStyle.normal,
            color: pending ? amber : AppColors.textSecondary(context),
          ),
        ),
        if (chip.detail.trim().isNotEmpty) ...[
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              chip.detail,
              maxLines: chip.ok ? 1 : 4,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontStyle: pending ? FontStyle.italic : FontStyle.normal,
                color: chip.ok ? AppColors.textTertiary(context) : AppColors.negativeAccentOf(context),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
