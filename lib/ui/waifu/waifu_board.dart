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
import 'package:provider/provider.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/chat_components/chat_components.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/widgets/warm_dialog.dart';

import 'waifu_coworker_face.dart';
import 'waifu_wizard_coworker_step.dart';

class WaifuTeamBar extends StatelessWidget {
  const WaifuTeamBar({super.key, required this.session, required this.select});
  final WaifuSession session;
  final ValueChanged<int> select;

  static Future<void> invite(BuildContext context, WaifuSession session, ValueChanged<int> select) async {
    final library = context.read<CharacterRepository?>()?.characters ?? <CharacterCard>[];
    final members = List.generate(session.memberCount, session.member);
    final available = library.where((card) => !members.any((m) => waifuSameCard(m, card))).toList();
    final card = await showWarmDialogOf<CharacterCard>(
      context,
      builder: (ctx) => WarmDialog(
        title: 'Add team member',
        width: 640,
        content: available.isEmpty
            ? const Text('No more characters available. Add a character to your library first.')
            : SizedBox(
                height: 410,
                child: WaifuWizardCoworkerStep(characters: available, selected: null, onSelected: (card) => Navigator.pop(ctx, card)),
              ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel'))],
      ),
    );
    if (card == null || !context.mounted || session.running) return;
    session.addMember(card);
    select(session.memberCount - 1);
  }

  @override
  Widget build(BuildContext context) {
    final locked = session.running || session.queued.isNotEmpty;
    return SizedBox(
      height: 58,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          const Center(child: Text('Reply from  ')),
          for (int i = 0; i < session.memberCount; i++)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Center(
                child: ChoiceChip(
                  avatar: CharacterPortrait(size: 24, file: waifuCoworkerFace(context, session.member(i)), shrinkIfEmpty: false),
                  label: Text(session.member(i).name),
                  selected: session.activeMember == i,
                  onSelected: locked ? null : (_) => select(i),
                ),
              ),
            ),
          IconButton(
            tooltip: 'Add team member',
            onPressed: locked ? null : () => invite(context, session, select),
            icon: const Icon(Icons.person_add_alt_1_outlined),
          ),
        ],
      ),
    );
  }
}

class WaifuBoard extends StatelessWidget {
  const WaifuBoard({super.key, required this.session, required this.changed, required this.discuss});
  final WaifuSession session;
  final VoidCallback changed;
  final ValueChanged<WaifuTask> discuss;

  Future<void> _edit(BuildContext context, [WaifuTask? task]) async {
    var title = task?.title ?? '';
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
                    for (int i = 0; i < session.memberCount; i++)
                      DropdownMenuItem(
                        value: i,
                        child: Text(session.member(i).name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => update(() => owner = v!),
                ),
                DropdownButtonFormField<WaifuLane>(
                  initialValue: lane,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: [for (final l in WaifuLane.values) DropdownMenuItem(value: l, child: Text(l.label))],
                  onChanged: (v) => update(() => lane = v!),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(onPressed: title.trim().isEmpty ? null : () => Navigator.pop(ctx, true), child: const Text('Save task')),
          ],
        ),
      ),
    );
    if (saved != true || !context.mounted) return;
    final item = task ?? session.addTask(title);
    item
      ..title = title.trim()
      ..owner = owner
      ..lane = lane;
    changed();
  }

  Widget _card(BuildContext context, WaifuTask task) {
    final member = session.member(task.owner);
    return Card(
      color: AppColors.cardOf(context),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _edit(context, task),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 6, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('#${session.tasks.indexOf(task) + 1}', style: Theme.of(context).textTheme.labelSmall),
              const SizedBox(height: 4),
              Text(task.title, style: const TextStyle(fontWeight: FontWeight.w600)),
              Row(
                children: [
                  CharacterPortrait(size: 22, file: waifuCoworkerFace(context, member), shrinkIfEmpty: false),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(member.name, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelMedium),
                  ),
                  IconButton(
                    tooltip: 'Draft message to ${member.name}',
                    onPressed: session.running ? null : () => discuss(task),
                    icon: const Icon(Icons.chat_bubble_outline, size: 18),
                  ),
                ],
              ),
            ],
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
        d.data.lane = lane;
        changed();
      },
      builder: (ctx, hover, _) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: AppColors.surfaceOf(context),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: hover.isEmpty ? AppColors.borderOf(context) : AppColors.porchAmberOf(context)),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(9),
              child: Row(
                children: [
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
              Expanded(child: Text('Project board', style: Theme.of(context).textTheme.titleLarge)),
              FilledButton.icon(onPressed: () => _edit(context), icon: const Icon(Icons.add), label: const Text('Task')),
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
