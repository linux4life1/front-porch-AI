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

import 'waifu_aero.dart';
import 'waifu_coworker_face.dart';

import 'package:flutter/material.dart';

import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/chat_components/chat_components.dart';
import 'package:front_porch_ai/ui/waifu/waifu_delete_session_dialog.dart';
import 'package:front_porch_ai/ui/pages/home/cards/home_card_menu.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

class WaifuProjectCard extends StatefulWidget {
  const WaifuProjectCard({
    super.key,
    required this.project,
    required this.onResume,
    required this.onNewSession,
    this.onForget,
    this.isNewest = false,
    this.index = 0,
    this.opening = false,
  });

  final WaifuProject project;
  final VoidCallback onResume;
  final VoidCallback onNewSession;
  final VoidCallback? onForget;
  final bool isNewest;
  final int index;

  final bool opening;

  @override
  State<WaifuProjectCard> createState() => _WaifuProjectCardState();
}

class _WaifuProjectCardState extends State<WaifuProjectCard> {
  var _hot = false;

  void _menu(Offset global) {
    final amber = AppColors.porchAmberOf(context);
    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(global.dx, global.dy, global.dx, 0),
      color: AppColors.surfaceContainerOf(context),
      items: [
        homeCardMenuItem(context, value: 'resume', icon: Icons.play_arrow_rounded, label: 'Resume', iconColor: amber),
        homeCardMenuItem(context, value: 'new', icon: Icons.add_comment_outlined, label: 'New session', iconColor: amber),
        if (widget.onForget != null)
          homeCardMenuItem(
            context,
            value: 'forget',
            icon: Icons.delete_outline,
            label: 'Forget this project',
            iconColor: AppColors.negativeAccentOf(context),
            labelColor: AppColors.negativeAccentOf(context),
          ),
      ],
    ).then((v) async {
      if (v == 'resume' && !widget.opening) widget.onResume();
      if (v == 'new') widget.onNewSession();
      if (v == 'forget') {
        if (!mounted) return;
        final ok = await showDialog<bool>(
          context: context,
          builder: (_) => WaifuDeleteSessionDialog(project: widget.project),
        );
        if (ok == true) widget.onForget?.call();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.project;
    final ice = AppColors.frostAccentOf(context);
    final latest = widget.isNewest;
    final body = Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: latest ? const Key('waifu-resume') : Key('waifu-project-${p.folderName}'),
        onTap: widget.opening ? null : widget.onResume,
        onSecondaryTapUp: (d) => _menu(d.globalPosition),
        onHover: (v) => setState(() => _hot = v),
        child: Container(
          constraints: BoxConstraints(minHeight: latest ? 196 : 80),
          padding: EdgeInsets.all(latest ? 18 : 6),
          child: Row(
            children: [
              if (widget.opening)
                CircularProgressIndicator(key: const Key('waifu-opening'), color: ice)
              else
                ClipOval(
                  child: CharacterPortrait(size: latest ? 72 : 46, file: waifuCoworkerFace(context, p.coworker), shrinkIfEmpty: false),
                ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (latest)
                      Text(
                        'CONTINUE WITH ${p.coworker.name.toUpperCase()}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: ice, fontWeight: FontWeight.bold, fontSize: 12, letterSpacing: 1.1),
                      ),
                    Text(
                      p.title.isEmpty ? p.folderName : p.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: latest ? Theme.of(context).textTheme.titleLarge : Theme.of(context).textTheme.titleMedium,
                    ),
                    if (!latest) Text(p.coworker.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Tooltip(
                      message: p.folderRoot,
                      child: Text(p.folderRoot, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                    ),
                    if (p.members != null && p.openTasks != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text('${p.members} member${p.members == 1 ? "" : "s"} · ${p.openTasks} open task${p.openTasks == 1 ? "" : "s"}'),
                      ),
                    if (latest)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Row(
                          children: [
                            Icon(Icons.play_arrow_rounded, color: ice),
                            const Text('Resume', style: TextStyle(fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              Builder(
                builder: (ctx) => IconButton(
                  key: Key('waifu-project-menu-${p.folderName}'),
                  tooltip: 'Project options',
                  icon: const Icon(Icons.more_horiz),
                  onPressed: () {
                    final box = ctx.findRenderObject() as RenderBox;
                    _menu(box.localToGlobal(Offset(0, box.size.height)));
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return latest ? AeroGlass(null, lit: _hot, child: body) : body;
  }
}
