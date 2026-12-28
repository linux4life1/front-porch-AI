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

import 'waifu_context_bar.dart';

import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/waifu/waifu_scope_badge.dart';

class WaifuSessionChrome extends StatelessWidget {
  const WaifuSessionChrome({super.key, required this.session});

  final WaifuSession session;

  @override
  Widget build(BuildContext context) {
    final folderName = p.basename(session.folderRoot);
    final title = session.title.isEmpty ? session.coworker.name : session.title;
    return Column(
      key: const Key('waifu-session-chrome'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 2),
        Wrap(
          spacing: 6,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            WaifuModeBadge(key: const Key('waifu-appbar-mode'), mode: session.mode),
            IgnorePointer(
              child: WaifuScopeBadge(key: const Key('waifu-appbar-scope'), pathMode: session.pathMode),
            ),
            Text(folderName, style: TextStyle(fontSize: 12, color: AppColors.textSecondary(context))),
          ],
        ),
        Text(
          session.folderRoot,
          key: const Key('waifu-appbar-path'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, color: AppColors.textTertiary(context)),
        ),
      ],
    );
  }
}

class WaifuToolsUnsupportedBanner extends StatelessWidget {
  const WaifuToolsUnsupportedBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: const Key('waifu-tools-unsupported-banner'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Text(
        kWaifuToolsUnsupported,
        style: TextStyle(color: AppColors.negativeAccentOf(context), fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class StudioTitle extends StatelessWidget {
  const StudioTitle({super.key, required this.session});
  final WaifuSession session;
  @override
  Widget build(BuildContext context) {
    final ice = AppColors.frostAccentOf(context);
    return Row(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: ice.withValues(alpha: .45), blurRadius: 12)],
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [ice, AppColors.surfaceOf(context), ice],
              stops: const [0, .57, 1],
            ),
          ),
          child: const Padding(padding: EdgeInsets.all(7), child: Icon(Icons.code_rounded)),
        ),
        const SizedBox(width: 10),
        const Text('Waifu Coder', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 19)),
        const SizedBox(width: 22),
        const Icon(Icons.folder_open, size: 19),
        const SizedBox(width: 6),
        Flexible(
          child: Tooltip(
            message: session.folderRoot,
            child: Text(
              session.title.isEmpty ? p.basename(session.folderRoot) : session.title,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15),
            ),
          ),
        ),
        const SizedBox(width: 8),
        WaifuModeBadge(mode: session.mode),
      ],
    );
  }
}

class StudioMeter extends StatelessWidget {
  const StudioMeter({super.key, required this.session, required this.onToggle, this.onCompact});
  final WaifuSession session;
  final VoidCallback onToggle;
  final VoidCallback? onCompact;
  @override
  Widget build(BuildContext context) {
    final s = session;
    final value = s.contextBudget > 0 ? (s.tokensUsed / s.contextBudget).clamp(0.0, 1.0) : 0.0;
    final unknown = !s.tokensFromApi && s.tokensUsed == 0;
    final hot = value >= kWaifuCompactAt;
    final count = s.showTokenCounts;
    final used = unknown ? '—' : '${s.tokensFromApi ? "" : "≈"}${count ? studioTokenCount(s.tokensUsed) : "${(value * 100).round()}%"}';
    final label = count
        ? '$used / ${studioTokenCount(s.contextBudget)}'
        : MediaQuery.sizeOf(context).width < 1050
        ? used
        : '$used context';
    final tooltip = unknown ? 'Waiting for the next model reading' : '${s.tokensFromApi ? "" : "Estimated "}${s.tokensUsed} / ${s.contextBudget} tokens';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: '$tooltip\nClick for ${count ? "percentage" : "token counts"}',
          child: TextButton.icon(
            key: const Key('waifu-meter'),
            onPressed: onToggle,
            icon: SizedBox.square(
              dimension: 19,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                value: value,
                backgroundColor: AppColors.borderOf(context),
                color: hot ? AppColors.negativeAccentOf(context) : AppColors.verifiedAccentOf(context),
              ),
            ),
            label: Text(
              label,
              style: TextStyle(color: AppColors.textPrimary(context), fontWeight: FontWeight.w600),
            ),
          ),
        ),
        if (hot && onCompact != null)
          IconButton(
            key: const Key('waifu-context-bar-compact'),
            tooltip: 'Fold older turns',
            onPressed: s.running ? null : onCompact,
            icon: const Icon(Icons.compress_rounded, size: 19),
          ),
        const SizedBox(width: 6),
      ],
    );
  }
}
