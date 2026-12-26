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

import 'waifu_practice_target.dart';

import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

class WaifuModeBar extends StatelessWidget {
  const WaifuModeBar({
    super.key,
    required this.mode,
    required this.onChanged,
    this.pathMode = WaifuPathMode.folderJail,
    this.onPathMode,
    this.enabled = true,
    bool? pathEnabled,
  }) : pathEnabled = pathEnabled ?? enabled;

  final WaifuMode mode;
  final ValueChanged<WaifuMode> onChanged;
  final WaifuPathMode pathMode;
  final ValueChanged<WaifuPathMode>? onPathMode;
  final bool enabled;

  final bool pathEnabled;

  @override
  Widget build(BuildContext context) {
    final ice = AppColors.frostAccentOf(context);
    final warning = AppColors.negativeAccentOf(context);
    final disk = pathMode == WaifuPathMode.wholeDisk;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surfaceOf(context).withValues(alpha: .38),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: ice.withValues(alpha: .22)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Row(
              children: [
                for (final m in WaifuMode.values)
                  Expanded(
                    child: practiceTarget(
                      context,
                      Tooltip(
                        message: waifuModeTooltip(m),
                        child: Material(
                          type: MaterialType.transparency,
                          child: InkWell(
                            key: Key('waifu-mode-${m.name}'),
                            borderRadius: BorderRadius.circular(11),
                            onTap: enabled ? () => onChanged(m) : null,
                            child: Semantics(
                              selected: m == mode,
                              button: true,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.symmetric(vertical: 9),
                                decoration: m == mode
                                    ? BoxDecoration(
                                        borderRadius: BorderRadius.circular(11),
                                        border: Border.all(color: (m == WaifuMode.yolo ? warning : ice).withValues(alpha: .65)),
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [(m == WaifuMode.yolo ? warning : ice).withValues(alpha: .42), ice.withValues(alpha: .11)],
                                        ),
                                      )
                                    : null,
                                child: Column(
                                  children: [
                                    Icon(
                                      switch (m) {
                                        WaifuMode.plan => Icons.route_outlined,
                                        WaifuMode.build => Icons.construction_rounded,
                                        WaifuMode.yolo => Icons.bolt_rounded,
                                      },
                                      size: 18,
                                      color: m == WaifuMode.yolo ? warning : AppColors.textPrimary(context),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(waifuModeLabel(m), style: TextStyle(fontSize: 12, fontWeight: m == mode ? FontWeight.bold : FontWeight.normal)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      aim: PracticeAim.build,
                      active: m == WaifuMode.build,
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        PopupMenuButton<WaifuPathMode>(
          tooltip: waifuPathModeSessionLine(pathMode),
          enabled: pathEnabled && onPathMode != null,
          initialValue: pathMode,
          onSelected: onPathMode,
          itemBuilder: (_) => [
            for (final scope in WaifuPathMode.values)
              PopupMenuItem(
                value: scope,
                key: Key('waifu-path-mode-${scope.name}'),
                child: ListTile(contentPadding: EdgeInsets.zero, title: Text(waifuPathModeTitle(scope)), subtitle: Text(waifuPathModeBlurb(scope))),
              ),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            child: Row(
              children: [
                Icon(disk ? Icons.warning_amber_rounded : Icons.shield_outlined, size: 18, color: disk ? warning : ice),
                const SizedBox(width: 9),
                Expanded(child: Text(disk ? 'Whole disk' : 'Project folder only', style: const TextStyle(fontSize: 13))),
                const Icon(Icons.expand_more, size: 18),
              ],
            ),
          ),
        ),
        if (mode == WaifuMode.yolo) Text(waifuYoloWarning(pathMode), style: TextStyle(color: warning, fontSize: 12)),
      ],
    );
  }
}
