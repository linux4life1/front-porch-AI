// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/services/waifu/waifu_practice_client.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

import 'waifu_practice_target.dart';
export 'waifu_practice_target.dart';

class PracticeBar extends StatelessWidget {
  const PracticeBar(this.instruction, {super.key, this.action});
  final String instruction;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final scope = PracticeScope.of(context)!;
    return Material(
      color: AppColors.cardOf(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            Icon(Icons.school_outlined, color: AppColors.frostAccentOf(context)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Clock workshop · Offline practice', style: Theme.of(context).textTheme.titleSmall),
                  Semantics(liveRegion: true, child: Text(instruction)),
                ],
              ),
            ),
            ?action,
            IconButton(tooltip: 'Restart tour', onPressed: scope.restart, icon: const Icon(Icons.restart_alt)),
            IconButton(tooltip: 'Exit tour', onPressed: scope.exit, icon: const Icon(Icons.close)),
          ],
        ),
      ),
    );
  }
}

/// The guide observes production controls. Only text entry is automated.
class PracticeGuide extends StatelessWidget {
  const PracticeGuide({super.key, required this.client, required this.board, required this.composer, required this.canRedo, required this.workspace});
  final WaifuPracticeClient client;
  final bool board, canRedo;
  final TextEditingController composer;
  final Widget workspace;

  bool get _done => client.tested && client.session.tasks.any((task) => task.lane == WaifuLane.done && task.reviewCredited);

  static void prepare(WaifuPracticeClient client, TextEditingController composer, bool board, bool canRedo) {
    final s = client.session;
    if (s.running || board || canRedo || composer.text.isNotEmpty) return;
    if (!client.inspected) {
      composer.text = 'Why does the clock show 1h 0m 1s?';
    } else if (client.edited && !client.tested && s.mode != WaifuMode.plan) {
      composer.text = 'Run the tests';
    } else if (client.tested && s.lessons.isEmpty && s.tasks.any((t) => t.lane == WaifuLane.done && t.reviewCredited)) {
      composer.text = '/remember Omit zero minutes from durations.';
    }
  }

  (PracticeAim, String) _step(BuildContext context, String draft) {
    final s = client.session;
    final task = s.tasks.firstOrNull;
    if (s.running) {
      return (PracticeAim.working, 'Watch the tool log. Check the request before allowing it once. All files, commands and permissions are simulated.');
    }
    if (board && MediaQuery.sizeOf(context).width < 1250 && (canRedo || !client.triedUndo && s.lastWrite != null)) {
      return (PracticeAim.chat, 'Return to Team chat for the turn controls beside the message box.');
    }
    if (canRedo) return (PracticeAim.redo, 'Redo restores the last turn. Click the highlighted arrow beside the message box.');
    if (draft.isNotEmpty) {
      if (board && MediaQuery.sizeOf(context).width < 1250) return (PracticeAim.chat, 'Return to Team chat to send the draft.');
      if (draft.startsWith('/remember')) return (PracticeAim.send, 'Send the prepared /remember command. Review the lesson before saving it.');
      if (!client.inspected) return (PracticeAim.send, 'The first question is ready. Click Send to ask your coworker to inspect the clock.');
      if (client.edited && !client.tested) return (PracticeAim.send, 'The test was denied. Send the prepared request to try again.');
      return (PracticeAim.send, 'Check the recipient and draft, then click Send. The task heading links this turn to the card.');
    }
    if (_done) {
      if (s.lessons.isNotEmpty) return (PracticeAim.finish, 'Lesson saved. Finish the tour to return to your own projects.');
      return (PracticeAim.chat, 'Return to Team chat to save a project lesson.');
    }
    if (task?.reviewer != null && client.tested) {
      return board
          ? (PracticeAim.edit, 'Click the pencil on the card, set Status to Done and save.')
          : (PracticeAim.board, 'Open Board to mark the reviewed task done.');
    }
    if (s.mode == WaifuMode.plan && !client.tested) {
      return board
          ? (PracticeAim.chat, 'Return to Team chat to switch modes.')
          : (PracticeAim.build, 'Plan is read-only. Choose Build under Workspace to practice an edit.');
    }
    if (task == null) {
      return board
          ? (PracticeAim.create, 'Choose + Task. The title is ready. Check the owner, set Status to In progress and save.')
          : (PracticeAim.board, 'Open Board to track the repair. A board is optional in a real project.');
    }
    if (task.lane == WaifuLane.backlog) {
      return board
          ? (PracticeAim.edit, 'Click the pencil on the card. Set Status to In progress and save.')
          : (PracticeAim.board, 'Open Board to start your task.');
    }
    if (!client.tested) {
      if (client.edited) return (PracticeAim.chat, 'Return to Team chat to retry the test.');
      return board
          ? (PracticeAim.draft, 'Use the speech bubble on the card to draft a message to ${s.member(task.owner).name}.')
          : (PracticeAim.board, 'Open Board to draft the assignment from the card.');
    }
    if (!client.triedUndo && s.lastWrite != null) {
      return (PracticeAim.undo, 'Inspect the change or open the full diff. Click Undo beside the message box to roll back this turn.');
    }
    if (s.roster.length < 2) return (PracticeAim.invite, 'Click Add team member to invite a second coworker for review.');
    if (!board) return (PracticeAim.board, 'Open Board to hand the repair to a reviewer.');
    if (task.lane != WaifuLane.review) return (PracticeAim.edit, 'Click the pencil on the card. Set Status to Review and save. The owner stays the same.');
    return (PracticeAim.review, 'Choose Draft review on the card and pick the other coworker. The message waits for you to send it.');
  }

  @override
  Widget build(BuildContext context) {
    final scope = PracticeScope.of(context)!;
    return ValueListenableBuilder(
      valueListenable: composer,
      child: workspace,
      builder: (context, value, child) {
        final (aim, instruction) = _step(context, value.text);
        return PracticeFocus(
          aim: aim,
          child: Scaffold(
            body: child,
            bottomNavigationBar: PracticeBar(
              instruction,
              action: _done
                  ? practiceTarget(
                      context,
                      FilledButton(onPressed: scope.finish, child: const Text('Finish')),
                      active: aim == PracticeAim.finish,
                    )
                  : null,
            ),
          ),
        );
      },
    );
  }
}
