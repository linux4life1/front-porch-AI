// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import 'waifu_practice_target.dart';

import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/widgets/warm_dialog.dart';

enum StudioCommand {
  help('Browse commands'),
  memory('Review, edit or remove project lessons'),
  learn('Draft a lesson from the last reply'),
  remember('Review a note before saving'),
  board('Open the team board'),
  chat('Return to team chat'),
  model('Configure shared and teammate models'),
  approvals('Review and revoke project and session approvals'),
  plan('Switch to read-only planning'),
  build('Switch to Build'),
  focus('Keep replies concise'),
  pair('Discuss important choices'),
  chatty('Speak during work'),
  compact('Fold older turns'),
  undo('Revert the last turn'),
  redo('Restore the reverted turn'),
  stop('Stop the current turn');

  const StudioCommand(this.description);
  final String description;
}

Future<StudioCommand?> commandGuide(BuildContext context) => showWarmDialogOf<StudioCommand>(
  context,
  builder: (ctx) => WarmDialog(
    title: 'Studio commands',
    width: 460,
    icon: Icons.terminal_rounded,
    content: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Pick a command to place it in the composer. Press Send to run it. Use // to send a literal slash.'),
          for (final cmd in StudioCommand.values.where((cmd) => cmd != StudioCommand.help))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text('/${cmd.name}', style: const TextStyle(fontFamily: 'monospace')),
              subtitle: Text(cmd.description),
              onTap: () => Navigator.pop(ctx, cmd),
            ),
        ],
      ),
    ),
    actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
  ),
);

Future<WaifuLesson?> editLesson(BuildContext context, WaifuLesson draft) {
  var note = draft.note;
  var trigger = draft.trigger;
  return showWarmDialogOf<WaifuLesson>(
    context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) => WarmDialog(
        title: 'Review project lesson',
        width: 470,
        icon: Icons.school_outlined,
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Keep reusable facts or steps. Saved lessons can be sent to the shared model on matching tasks. Remove secrets and check any suggested commands.',
              ),
              const SizedBox(height: 16),
              TextFormField(
                initialValue: note,
                readOnly: PracticeScope.of(ctx) != null,
                autofocus: true,
                key: const Key('waifu-lesson-note'),
                maxLength: WaifuLesson.noteLimit,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(labelText: 'What should the team remember?'),
                onChanged: (v) => update(() => note = v),
              ),
              TextFormField(
                initialValue: trigger,
                readOnly: PracticeScope.of(ctx) != null,
                key: const Key('waifu-lesson-trigger'),
                maxLength: WaifuLesson.triggerLimit,
                decoration: const InputDecoration(labelText: 'Match any phrase, separated by commas', helperText: 'Leave blank for general project knowledge.'),
                onChanged: (v) => update(() => trigger = v),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          practiceTarget(
            ctx,
            FilledButton(
              onPressed:
                  note.trim().isEmpty || note.length > WaifuLesson.noteLimit || (trigger.trim().isNotEmpty && trigger.split(',').every((s) => s.trim().isEmpty))
                  ? null
                  : () => Navigator.pop(ctx, WaifuLesson(trigger.trim(), note.trim())),
              child: const Text('Save lesson'),
            ),
            active: note.trim().isNotEmpty,
          ),
        ],
      ),
    ),
  );
}

Future<void> showLessons(BuildContext context, WaifuSession session, VoidCallback save) => showWarmDialogOf<void>(
  context,
  builder: (ctx) => StatefulBuilder(
    builder: (ctx, update) => WarmDialog(
      title: 'Project memory',
      icon: Icons.bookmarks_outlined,
      width: 490,
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              key: const Key('waifu-auto-learn'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Learn automatically'),
              subtitle: const Text(
                'After work settles, send the latest task and visible reply to the shared model for one extra call. Save a useful lesson automatically for this team. May use tokens and GPU time.',
              ),
              value: session.autoLearn,
              onChanged: (v) {
                update(() => session.autoLearn = v);
                save();
              },
            ),
            const Text(
              'Each task uses up to three lessons. Matching phrases come first, then recent general notes. Removing a lesson stops future recall. Prior messages remain.',
            ),
            if (session.lessons.length >= WaifuLesson.capacity) const Text('Memory is full. Remove a lesson to resume automatic learning.'),
            if (session.lessons.isEmpty) const Padding(padding: EdgeInsets.only(top: 16), child: Text('Use /learn after a useful reply or add a lesson here.')),
            for (final l in session.lessons.reversed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.note),
                subtitle: Text('${l.automatic ? "Auto · " : ""}${l.trigger.isEmpty ? 'General' : l.trigger}'),
                onTap: () async {
                  final result = await editLesson(ctx, l);
                  if (result != null && ctx.mounted) {
                    update(() {
                      session.lessons.remove(l);
                      session.lessons.add(result);
                    });
                    save();
                  }
                },
                trailing: IconButton(
                  tooltip: 'Remove lesson',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    final confirmed = await showWarmDialogOf<bool>(
                      ctx,
                      builder: (dialog) => WarmDialog(
                        title: 'Remove lesson?',
                        content: SingleChildScrollView(child: Text(l.note)),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
                          TextButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Remove')),
                        ],
                      ),
                    );
                    if (confirmed == true && ctx.mounted) {
                      update(() => session.lessons.remove(l));
                      save();
                    }
                  },
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        FilledButton(
          onPressed: session.lessons.length >= WaifuLesson.capacity
              ? null
              : () async {
                  final l = await editLesson(ctx, const WaifuLesson('', ''));
                  if (l != null && ctx.mounted) {
                    update(() => session.lessons.add(l));
                    save();
                  }
                },
          child: const Text('Add lesson'),
        ),
      ],
    ),
  ),
);

Future<void> showWaifuApprovals(BuildContext context, WaifuSession session, VoidCallback changed) async {
  final approvals = session.approvals;
  await showWarmDialogOf<void>(
    context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) => WarmDialog(
        title: 'Approvals',
        icon: Icons.verified_user_outlined,
        width: 520,
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(session.folderRoot, style: Theme.of(ctx).textTheme.titleSmall),
              const SizedBox(height: 8),
              const Text(
                'All teammates share these Build permissions in folder mode. Project approvals survive reopening. File approvals expire when you leave.',
              ),
              const SizedBox(height: 12),
              if (approvals.allowed.isEmpty) const Text('No saved approvals.'),
              for (final grant in approvals.allowed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(grant.label),
                  subtitle: Text(grant.project ? 'This project' : 'This session'),
                  trailing: TextButton(
                    onPressed: () {
                      refresh(() => approvals.revoke(grant));
                      changed();
                    },
                    child: const Text('Revoke'),
                  ),
                ),
              if (approvals.recent.isNotEmpty) ...[
                const Divider(),
                Text('Recent decisions this session', style: Theme.of(ctx).textTheme.titleSmall),
                for (final entry in approvals.recent) Padding(padding: const EdgeInsets.only(top: 8), child: Text(entry)),
              ],
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
      ),
    ),
  );
}
