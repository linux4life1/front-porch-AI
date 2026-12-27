// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'waifu_practice_target.dart';

import 'package:front_porch_ai/services/waifu/waifu_practice_client.dart';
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
import 'waifu_wizard_coworker_step.dart';

class WaifuTeamBar extends StatelessWidget {
  const WaifuTeamBar({super.key, required this.session, required this.select});
  final WaifuSession session;
  final ValueChanged<int> select;

  static Future<void> invite(BuildContext context, WaifuSession session, ValueChanged<int> select) async {
    final library = session.coworker is PracticeCoworker
        ? WaifuPracticeClient.library()
        : context.read<CharacterRepository?>()?.characters ?? <CharacterCard>[];
    final members = session.roster.map(session.member);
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
          const Center(child: Text('Reply from  ')),
          for (final i in session.roster)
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
          practiceTarget(
            context,
            IconButton(
              tooltip: 'Add team member',
              onPressed: locked ? null : () => invite(context, session, select),
              icon: const Icon(Icons.person_add_alt_1_outlined),
            ),
            aim: PracticeAim.invite,
          ),
        ],
      ),
    );
  }
}

class StudioTeam extends StatelessWidget {
  const StudioTeam({super.key, required this.session, required this.select, this.controls});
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
          Text('Assigned to ${card.name}', style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          if (!s.tasks.any((t) => t.owner == s.activeMember && t.lane != WaifuLane.done)) const Text('No open tasks'),
          for (final task in s.tasks.where((t) => t.owner == s.activeMember && t.lane != WaifuLane.done))
            Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('•  ${task.title}')),
        ],
      ),
    );
  }
}

class StudioRoster extends StatelessWidget {
  const StudioRoster({super.key, required this.session, required this.select, this.reaction});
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
              child: Text('Studio team', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
            practiceTarget(
              context,
              IconButton(
                tooltip: 'Add team member',
                onPressed: locked ? null : () => WaifuTeamBar.invite(context, s, select),
                icon: const Icon(Icons.person_add_alt_1_outlined),
              ),
              aim: PracticeAim.invite,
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
                            colors: [AppColors.frostAccentOf(context).withValues(alpha: .45), AppColors.cardOf(context).withValues(alpha: .7)],
                          ),
                        ),
                        child: Text(card.name.characters.take(1).toString(), style: Theme.of(context).textTheme.displayMedium),
                      )
                    : CharacterPortrait(size: box.maxWidth, file: waifuCoworkerFace(context, card), imageKey: '${s.activeMember}', shrinkIfEmpty: false),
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
              avatar: ClipOval(child: CharacterPortrait(size: 34, file: waifuCoworkerFace(context, s.member(i)), shrinkIfEmpty: false)),
              avatarBoxConstraints: const BoxConstraints.tightFor(width: 34, height: 34),
              selectedColor: AppColors.frostAccentOf(context).withValues(alpha: .25),
              backgroundColor: AppColors.cardOf(context).withValues(alpha: .36),
              side: BorderSide(color: i == s.activeMember ? AppColors.frostAccentOf(context) : AppColors.borderOf(context)),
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
                        waifuMemberModelLabel(s.modelChoice(i)),
                        i == s.activeMember ? (s.running ? 'Working' : 'Replying next') : 'Available',
                      ].join(' · '),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary(context)),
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
  const StudioReview({super.key, required this.session, required this.task, required this.changed, required this.receipt, required this.openHistory});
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
            Text('#${session.tasks.indexOf(t) + 1}   ${t.title}', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('${session.member(t.owner).name} · ${t.lane.label}'),
                if (t.reviewer case final int reviewer) Text('Reviewed by ${session.member(reviewer).name}'),
                AeroAction(icon: Icons.history, label: 'Task history', press: () => openHistory(t)),
                AeroAction(
                  icon: Icons.arrow_forward_rounded,
                  press: () {
                    session.moveTask(t, WaifuLane.values[(t.lane.index + 1) % 4]);
                    changed();
                  },
                  label: const ['Start task', 'Move to review', 'Mark done', 'Reopen'][t.lane.index],
                ),
              ],
            ),
            const Divider(height: 22),
          ],
          const Row(
            children: [
              Icon(Icons.difference_outlined, size: 18),
              SizedBox(width: 8),
              Text('Latest turn', style: TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 10),
          if (receipt != null) receipt! else const Text('No edit preview for the latest project turn.'),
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
