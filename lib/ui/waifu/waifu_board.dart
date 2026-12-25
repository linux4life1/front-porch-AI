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
import 'waifu_task_history.dart';
import 'waifu_aero.dart';
import 'waifu_member_model_dialog.dart';
import 'waifu_wizard_coworker_step.dart';

class WaifuTeamBar extends StatelessWidget {
  const WaifuTeamBar({super.key, required this.session, required this.select});
  final WaifuSession session;
  final ValueChanged<int> select;

  static Future<void> invite(
    BuildContext context,
    WaifuSession session,
    ValueChanged<int> select,
  ) async {
    final library =
        context.read<CharacterRepository?>()?.characters ?? <CharacterCard>[];
    final members = session.roster.map(session.member);
    final available = library
        .where((card) => !members.any((m) => waifuSameCard(m, card)))
        .toList();
    final card = await showWarmDialogOf<CharacterCard>(
      context,
      builder: (ctx) => WarmDialog(
        title: 'Add team member',
        width: 640,
        content: available.isEmpty
            ? const Text(
                'No more characters available. Add a character to your library first.',
              )
            : SizedBox(
                height: 410,
                child: WaifuWizardCoworkerStep(
                  characters: available,
                  selected: null,
                  onSelected: (card) => Navigator.pop(ctx, card),
                ),
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (card == null || !context.mounted || session.running) return;
    select(session.invite(card));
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
          WaifuMemberModelButton(
            session: session,
            slot: session.activeMember,
            onChanged: () => select(session.activeMember),
          ),
          const Center(child: Text('Reply from  ')),
          for (final i in session.roster)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Center(
                child: ChoiceChip(
                  avatar: CharacterPortrait(
                    size: 24,
                    file: waifuCoworkerFace(context, session.member(i)),
                    shrinkIfEmpty: false,
                  ),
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
                    for (final i in session.roster)
                      DropdownMenuItem(
                        value: i,
                        child: Text(
                          session.member(i).name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => update(() => owner = v!),
                ),
                DropdownButtonFormField<WaifuLane>(
                  initialValue: lane,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: [
                    for (final l in WaifuLane.values)
                      DropdownMenuItem(value: l, child: Text(l.label)),
                  ],
                  onChanged: (v) => update(() => lane = v!),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: title.trim().isEmpty
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: const Text('Save task'),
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
                      Text(
                        '#${session.tasks.indexOf(task) + 1}',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                      const Spacer(),
                      if (task.lane == WaifuLane.done)
                        Icon(
                          Icons.check_circle,
                          size: 17,
                          color: AppColors.verifiedAccentOf(context),
                        ),
                      IconButton(
                        tooltip: 'Edit task',
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(),
                        padding: const EdgeInsets.all(4),
                        onPressed: () => _edit(context, task),
                        icon: const Icon(Icons.edit_outlined, size: 15),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    task.title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (task.lane == WaifuLane.review &&
                      session.roster.length > 1)
                    PopupMenuButton<int>(
                      tooltip: 'Choose reviewer',
                      enabled: !session.running && session.queued.isEmpty,
                      itemBuilder: (_) => [
                        for (final i in session.roster)
                          if (i != task.owner)
                            PopupMenuItem(
                              value: i,
                              child: Text(
                                'Ask ${session.member(i).name} to review',
                              ),
                            ),
                      ],
                      onSelected: (i) => discuss(task, i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Row(
                          children: [
                            Icon(
                              Icons.rate_review_outlined,
                              size: 16,
                              color: AppColors.frostAccentOf(context),
                            ),
                            const SizedBox(width: 6),
                            const Expanded(
                              child: Text(
                                'Draft review',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                            const Icon(Icons.expand_more, size: 16),
                          ],
                        ),
                      ),
                    ),
                  Row(
                    children: [
                      CharacterPortrait(
                        size: 22,
                        file: waifuCoworkerFace(context, member),
                        shrinkIfEmpty: false,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          member.name,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Task history',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => openHistory(task),
                        icon: const Icon(Icons.history, size: 16),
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
                        child: Text(
                          lane.label,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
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
                            child: SizedBox(
                              width: 200,
                              child: _card(context, t),
                            ),
                          ),
                          childWhenDragging: Opacity(
                            opacity: 0.35,
                            child: _card(context, t),
                          ),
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
              Text(
                'Project board',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  '${session.tasks.where((t) => t.lane == WaifuLane.done).length} of ${session.tasks.length} done',
                ),
              ),
              AeroAction(
                label: 'Task',
                icon: Icons.add,
                press: () => _edit(context),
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
                  for (final lane in WaifuLane.values)
                    SizedBox(
                      width: (size.maxWidth / 4).clamp(180.0, double.infinity),
                      child: _lane(context, lane),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class StudioTeam extends StatelessWidget {
  const StudioTeam({
    super.key,
    required this.session,
    required this.select,
    this.controls,
  });
  final Widget? controls;
  final WaifuSession session;
  final ValueChanged<int> select;
  @override
  Widget build(BuildContext context) {
    final s = session;
    final card = s.coworker;
    return AeroGlass(
      s,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          controls ?? StudioRoster(session: s, select: select),
          const Divider(height: 30),
          Text(
            'Assigned to ${card.name}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          if (!s.tasks.any(
            (t) => t.owner == s.activeMember && t.lane != WaifuLane.done,
          ))
            const Text('No open tasks'),
          for (final task in s.tasks.where(
            (t) => t.owner == s.activeMember && t.lane != WaifuLane.done,
          ))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('•  ${task.title}'),
            ),
        ],
      ),
    );
  }
}

class StudioRoster extends StatelessWidget {
  const StudioRoster({
    super.key,
    required this.session,
    required this.select,
    this.reaction,
  });
  final WaifuSession session;
  final ValueChanged<int> select;
  final Widget? reaction;
  @override
  Widget build(BuildContext context) {
    final s = session;
    final card = s.coworker;
    final locked = s.running || s.queued.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.groups_outlined),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Studio team',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
            WaifuMemberModelButton(
              session: s,
              slot: s.activeMember,
              onChanged: () => select(s.activeMember),
            ),
            IconButton(
              tooltip: 'Add team member',
              onPressed: locked
                  ? null
                  : () => WaifuTeamBar.invite(context, s, select),
              icon: const Icon(Icons.person_add_alt_1_outlined),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Stack(
          alignment: Alignment.bottomRight,
          children: [
            LayoutBuilder(
              builder: (ctx, box) => ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: waifuCoworkerFace(context, card) == null
                    ? Container(
                        height: box.maxWidth * .64,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            colors: [
                              AppColors.frostAccentOf(context)
                                  .withValues(alpha: .45),
                              AppColors.cardOf(context).withValues(alpha: .7),
                            ],
                          ),
                        ),
                        child: Text(
                          card.name.characters.take(1).toString(),
                          style: Theme.of(context).textTheme.displayMedium,
                        ),
                      )
                    : CharacterPortrait(
                        size: box.maxWidth,
                        file: waifuCoworkerFace(context, card),
                        imageKey: '${s.activeMember}',
                        shrinkIfEmpty: false,
                      ),
              ),
            ),
            ?reaction,
          ],
        ),
        const SizedBox(height: 12),
        for (final i in s.roster)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: ChoiceChip(
              showCheckmark: false,
              selected: s.activeMember == i,
              onSelected: locked ? null : (_) => select(i),
              avatar: ClipOval(
                child: CharacterPortrait(
                  size: 34,
                  file: waifuCoworkerFace(context, s.member(i)),
                  shrinkIfEmpty: false,
                ),
              ),
              avatarBoxConstraints: const BoxConstraints.tightFor(
                width: 34,
                height: 34,
              ),
              selectedColor: AppColors.frostAccentOf(context)
                  .withValues(alpha: .25),
              backgroundColor: AppColors.cardOf(context).withValues(alpha: .36),
              side: BorderSide(
                color: i == s.activeMember
                    ? AppColors.frostAccentOf(context)
                    : AppColors.borderOf(context),
              ),
              padding: const EdgeInsets.all(9),
              label: SizedBox(
                width: double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.member(i).name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      [
                        if (s.role(i) != StudioRole.general) s.role(i).label,
                        if (s.model(i) != null) 'Local',
                        i == s.activeMember
                            ? (s.running ? 'Working' : 'Replying next')
                            : 'Available',
                      ].join(' · '),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class StudioReview extends StatelessWidget {
  const StudioReview({
    super.key,
    required this.session,
    required this.task,
    required this.changed,
    required this.receipt,
    required this.openHistory,
  });
  final WaifuSession session;
  final WaifuTask? task;
  final VoidCallback changed;
  final Widget? receipt;
  final ValueChanged<WaifuTask> openHistory;
  @override
  Widget build(BuildContext context) {
    final t = task;
    return AeroGlass(
      session,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          if (t != null) ...[
            Text(
              '#${session.tasks.indexOf(t) + 1}   ${t.title}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('${session.member(t.owner).name} · ${t.lane.label}'),
                if (t.reviewer case final int reviewer)
                  Text('Reviewed by ${session.member(reviewer).name}'),
                AeroAction(
                  icon: Icons.history,
                  label: 'Task history',
                  press: () => openHistory(t),
                ),
                AeroAction(
                  icon: Icons.arrow_forward_rounded,
                  press: () {
                    session.moveTask(
                      t,
                      WaifuLane.values[(t.lane.index + 1) % 4],
                    );
                    changed();
                  },
                  label: const [
                    'Start task',
                    'Move to review',
                    'Mark done',
                    'Reopen',
                  ][t.lane.index],
                ),
              ],
            ),
            const Divider(height: 22),
          ],
          const Row(
            children: [
              Icon(Icons.difference_outlined, size: 18),
              SizedBox(width: 8),
              Text(
                'Latest turn',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (receipt != null)
            receipt!
          else
            const Text('No edit preview for the latest project turn.'),
          if (receipt == null && session.latestPatches.isNotEmpty)
            TextButton.icon(
              icon: const Icon(Icons.difference_outlined),
              label: const Text('Full turn diff'),
              onPressed: () => openWaifuDiffs(context, session.latestPatches),
            ),
        ],
      ),
    );
  }
}
