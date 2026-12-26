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

import 'package:front_porch_ai/services/waifu/waifu_practice_client.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/chat_components/chat_components.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/widgets/warm_dialog.dart';

import 'waifu_coworker_face.dart';
import 'waifu_aero.dart';

export 'waifu_studio_team.dart';

class WaifuBoard extends StatelessWidget {
  const WaifuBoard({
    super.key,
    required this.session,
    required this.changed,
    required this.discuss,
    required this.openHistory,
    required this.pick,
    required this.selected,
  });
  final ValueChanged<WaifuTask> pick;
  final WaifuTask? selected;
  final WaifuSession session;
  final VoidCallback changed;
  final void Function(WaifuTask, [int?]) discuss;
  final ValueChanged<WaifuTask> openHistory;

  Future<void> _edit(BuildContext context, [WaifuTask? task]) async {
    final practice = PracticeScope.of(context) != null;
    var title = task?.title ?? (practice ? WaifuPracticeClient.title : '');
    final next = switch (task?.lane) {
      WaifuLane.active => WaifuLane.review,
      WaifuLane.review => WaifuLane.done,
      _ => WaifuLane.active,
    };
    var owner = task?.owner ?? session.activeMember;
    var lane = task?.lane ?? WaifuLane.backlog;
    final saved = await showWarmDialogOf<bool>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => WarmDialog(
          title: task == null ? 'New task' : 'Edit task',
          width: 420,
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: title,
                  readOnly: practice,
                  autofocus: true,
                  maxLength: 240,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Task title'),
                  onChanged: (v) => update(() => title = v),
                ),
                DropdownButtonFormField<int>(
                  initialValue: owner,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Owner'),
                  items: [
                    for (final i in session.roster)
                      DropdownMenuItem(
                        value: i,
                        child: Text(session.member(i).name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => update(() => owner = v!),
                ),
                practiceTarget(
                  ctx,
                  DropdownButtonFormField<WaifuLane>(
                    initialValue: lane,
                    decoration: InputDecoration(
                      labelText: 'Status',
                      contentPadding: practice ? const EdgeInsets.symmetric(horizontal: 12, vertical: 14) : null,
                    ),
                    selectedItemBuilder: practice ? (_) => [for (final l in WaifuLane.values) Text(l.label)] : null,
                    items: [
                      for (final l in WaifuLane.values)
                        DropdownMenuItem(
                          value: l,
                          child: practiceTarget(ctx, Text(l.label), active: l == next && lane != next, reveal: false),
                        ),
                    ],
                    onChanged: (v) => update(() => lane = v!),
                  ),
                  active: lane != next,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            practiceTarget(
              ctx,
              FilledButton(onPressed: title.trim().isEmpty ? null : () => Navigator.pop(ctx, true), child: const Text('Save task')),
              active: lane == next,
            ),
          ],
        ),
      ),
    );
    if (saved != true || !context.mounted) return;
    final item = task ?? session.addTask(title);
    item.title = title.trim();
    session.moveTask(item, lane, owner: owner);
    pick(item);
    changed();
  }

  Widget _card(BuildContext context, WaifuTask task) {
    final member = session.member(task.owner);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: AeroGlass(
        session,
        solid: true,
        lit: selected == task,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () {
              final size = MediaQuery.sizeOf(context);
              if (size.width < 1060 || size.height < 730) {
                _edit(context, task);
              } else {
                pick(task);
              }
            },

            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 6, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text('#${session.tasks.indexOf(task) + 1}', style: Theme.of(context).textTheme.labelMedium),
                      const Spacer(),
                      if (task.lane == WaifuLane.done) Icon(Icons.check_circle, size: 17, color: AppColors.verifiedAccentOf(context)),
                      practiceTarget(
                        context,
                        IconButton(
                          tooltip: 'Edit task',
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(),
                          padding: const EdgeInsets.all(4),
                          onPressed: () => _edit(context, task),
                          icon: const Icon(Icons.edit_outlined, size: 15),
                        ),
                        aim: PracticeAim.edit,
                        active: session.tasks.firstOrNull == task,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(task.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (task.lane == WaifuLane.review && session.roster.length > 1)
                    practiceTarget(
                      context,
                      PopupMenuButton<int>(
                        tooltip: 'Choose reviewer',
                        enabled: !session.running && session.queued.isEmpty,
                        itemBuilder: (_) => [
                          for (final i in session.roster)
                            if (i != task.owner) PopupMenuItem(value: i, child: practiceTarget(context, Text('Ask ${session.member(i).name} to review'))),
                        ],
                        onSelected: (i) => discuss(task, i),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Row(
                            children: [
                              Icon(Icons.rate_review_outlined, size: 16, color: AppColors.frostAccentOf(context)),
                              const SizedBox(width: 6),
                              const Expanded(child: Text('Draft review', style: TextStyle(fontSize: 12))),
                              const Icon(Icons.expand_more, size: 16),
                            ],
                          ),
                        ),
                      ),
                      aim: PracticeAim.review,
                      active: session.tasks.firstOrNull == task,
                    ),
                  Row(
                    children: [
                      CharacterPortrait(size: 22, file: waifuCoworkerFace(context, member), shrinkIfEmpty: false),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(member.name, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelMedium),
                      ),
                      IconButton(
                        tooltip: 'Task history',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => openHistory(task),
                        icon: const Icon(Icons.history, size: 16),
                      ),
                      practiceTarget(
                        context,
                        IconButton(
                          tooltip: 'Draft message to ${member.name}',
                          onPressed: session.running ? null : () => discuss(task),
                          icon: const Icon(Icons.chat_bubble_outline, size: 18),
                        ),
                        aim: PracticeAim.draft,
                        active: session.tasks.firstOrNull == task,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _lane(BuildContext context, WaifuLane lane) {
    final items = session.tasks.where((t) => t.lane == lane).toList();
    return DragTarget<WaifuTask>(
      onWillAcceptWithDetails: (d) => d.data.lane != lane,
      onAcceptWithDetails: (d) {
        session.moveTask(d.data, lane);
        changed();
      },
      builder: (ctx, hover, _) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: AeroGlass(
          session,
          lit: hover.isNotEmpty,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(9),
                  child: Row(
                    children: [
                      Icon(
                        Icons.circle,
                        size: 11,
                        color: [
                          AppColors.textSecondary(context),
                          AppColors.frostAccentOf(context),
                          AppColors.emotionAccentOf(context),
                          AppColors.verifiedAccentOf(context),
                        ][lane.index],
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(lane.label, style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      Text('${items.length}'),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    children: [
                      for (final t in items)
                        Draggable<WaifuTask>(
                          data: t,
                          feedback: Material(
                            type: MaterialType.transparency,
                            child: SizedBox(width: 200, child: _card(context, t)),
                          ),
                          childWhenDragging: Opacity(opacity: 0.35, child: _card(context, t)),
                          child: _card(context, t),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(10),
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 16),
          child: Row(
            children: [
              Text('Project board', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(width: 16),
              Expanded(child: Text('${session.tasks.where((t) => t.lane == WaifuLane.done).length} of ${session.tasks.length} done')),
              practiceTarget(
                context,
                AeroAction(label: 'Task', icon: Icons.add, press: () => _edit(context)),
                aim: PracticeAim.create,
              ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, size) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final lane in WaifuLane.values) SizedBox(width: (size.maxWidth / 4).clamp(180.0, double.infinity), child: _lane(context, lane)),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
