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
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

class WaifuLibraryToolsTile extends StatelessWidget {
  const WaifuLibraryToolsTile({super.key, required this.session, this.onChanged});

  final WaifuSession session;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    String toolsPath = 'tools';
    String skillsPath = 'skills';
    try {
      final storage = Provider.of<StorageService>(context, listen: false);
      final root = storage.rootPath;
      if (root != null) {
        toolsPath = p.join(root, 'tools');
        skillsPath = p.join(root, 'skills');
      }
    } on ProviderNotFoundException {
      /* no-op */
    }

    return Tooltip(
      message:
          'Library recipes from $toolsPath apply on the next message. Coding skills live in $skillsPath as <name>/SKILL.md. Skills ask first except in Yolo.',
      child: Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Row(
          children: [
            Icon(Icons.extension_outlined, size: 18, color: AppColors.frostAccentOf(context)),
            const SizedBox(width: 9),
            const Expanded(child: Text('Library tools', style: TextStyle(fontSize: 13))),
            Switch(
              key: const Key('waifu-tools-opt-in'),
              value: session.mcpOptIn,
              onChanged: onChanged,
              inactiveTrackColor: AppColors.cardOf(context).withValues(alpha: .52),
              inactiveThumbColor: AppColors.textSecondary(context),
              activeTrackColor: AppColors.frostAccentOf(context).withValues(alpha: .3),
              activeThumbColor: AppColors.frostAccentOf(context),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ],
        ),
      ),
    );
  }
}
