// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

import 'waifu_aero.dart';
import 'waifu_mode_bar.dart';
import 'waifu_session_chrome.dart';
import 'waifu_tool_log.dart';
import 'waifu_work_strip.dart';

// A checkpoint indexes the script. Everything on screen, including the test
// result, is reconstructed from it. There is no harness or live project.
enum _Scene {
  welcome('Meet your team', 'Morning, Captain! I’m Clover. Our airship’s clock has a tiny bug. Let’s fix it together before we take off.'),
  scope(
    'Choose your boundaries',
    'Plan is for inspection. Build lets us edit and run commands. Yolo skips prompts. Check the project folder first and only run code you trust.',
  ),
  meter('Read the context meter', 'That ring is our fuel gauge for conversation space. Tap it to see token counts instead of a percentage.'),
  board(
    'Hand off a task',
    'Open Board to plan our repair. In a real project, use /model to set each teammate’s role and model. Teammates use the shared model by default.',
  ),
  create('Create a task', 'The clock shows 1h 0m 1s. We want 1h 1s. Choose Task to create a card.'),
  assign(
    'Assign the repair',
    'I’m the owner and the status is In progress. Save the task, then use the message button on my card to prepare a draft.',
  ),
  draft('Draft the assignment', 'Draft a message to me. The task heading keeps our conversation and changes together in Task history.'),
  build(
    'Switch to Build',
    'Switch to Build before you send. The file tools can inspect our project without prompting. I’ll ask before changing duration.py.',
  ),
  send('Send the assignment', 'That task is in your composer now. A draft waits for your say-so. Press Send to put me to work.'),
  permission(
    'Check the request',
    'I found the loose cog. The formatter always prints minutes. Allow once covers this edit. Allow file this session covers repeat edits to this file until you leave. Choose how to proceed.',
    tool: 'read',
    detail: 'duration.py',
  ),
  undo(
    'Inspect the diff',
    'There! The green line skips empty minutes. Try Undo so you know how to take a change back.',
    tool: 'edit',
    detail: 'duration.py',
  ),
  redo('Restore the change', 'Back to the original line. Hit Redo to put our fix back in place.'),
  tests(
    'Approve a test run',
    'Tests run project code and can change files. Only remember a command for a project you trust. Let’s practice with this simulated test. No real permission will be saved.',
  ),
  review(
    'Move the task to review',
    'Both examples passed. In a real project, open /approvals to revoke saved permissions. Now move the card to Review.',
    tool: 'bash',
    detail: 'pytest test_duration.py',
  ),
  reviewer('Draft a review', 'Open Draft review on the card. Pick Luna to review my change. I’ll stay the owner.'),
  sendReview('Send the review draft', 'Check the draft and press Send. Selecting a reviewer alone never sends the message.'),
  done(
    'Close the task',
    'Director, I checked both readings. At 3,601 seconds the empty minute drops out. At 3,661 seconds the minute stays. Mark it done.',
    tool: 'read',
    detail: 'duration.py · review',
    speaker: 'Luna',
  ),
  memory(
    'Keep a project lesson',
    'Use /remember to draft a lesson. Check it for secrets before saving. Open Project memory to manage lessons and optional automatic learning.',
  ),
  finish(
    'Ready for takeoff',
    'The clock’s ticking true. Choose New project or resume a team from the Waifu Coder home screen. Type /help in the workspace for commands. Choose Take the tour on the home screen to practice again.',
  );

  const _Scene(this.title, this.line, {this.tool, this.detail, this.speaker = 'Clover'});
  final String title, line, speaker;
  final String? tool, detail;
}

class WaifuPractice extends StatefulWidget {
  const WaifuPractice({super.key, this.store});
  final WaifuStore? store;
  @override
  State<WaifuPractice> createState() => _WaifuPracticeState();
}

class _WaifuPracticeState extends State<WaifuPractice> {
  final demo =
      WaifuSession(
          folderRoot: 'practice',
          coworker: CharacterCard(name: 'Clover'),
          mode: WaifuMode.plan,
        )
        ..tokensUsed = 2048
        ..contextBudget = 8192
        ..tokensFromApi = true
        ..rain = false;
  static const title = 'Hide empty minutes';
  late final card = demo.addTask(title);
  String get task => '${demo.taskPrefix(card)}$title';

  // Stable v1 checkpoint IDs. Append new steps here even if they play earlier.
  static const checkpoints = [
    _Scene.welcome,
    _Scene.scope,
    _Scene.meter,
    _Scene.board,
    _Scene.assign,
    _Scene.build,
    _Scene.send,
    _Scene.permission,
    _Scene.undo,
    _Scene.redo,
    _Scene.review,
    _Scene.done,
    _Scene.memory,
    _Scene.finish,
    _Scene.create,
    _Scene.draft,
    _Scene.tests,
    _Scene.reviewer,
    _Scene.sendReview,
  ];
  static const edit = WaifuWriteRecord(
    relativePath: 'duration.py',
    before: 'parts.append(f"{minutes}m")',
    after: 'if minutes:\n    parts.append(f"{minutes}m")',
  );
  _Scene scene = _Scene.welcome;
  bool loading = true, saveFailed = false;
  String? hint;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final n = await widget.store?.practiceStep() ?? 0;
    if (!mounted) return;
    setState(() {
      loading = false;
      _select(n >= 0 && n < checkpoints.length ? checkpoints[n].index : 0);
    });
  }

  void _select(int n) {
    scene = _Scene.values[n];
    hint = null;
    demo.showTokenCounts = n > _Scene.meter.index;
    demo.mode = n > _Scene.build.index ? WaifuMode.build : WaifuMode.plan;
  }

  Future<void> _persist(int n) async {
    try {
      await widget.store?.savePracticeStep(checkpoints.indexOf(_Scene.values[n]));
    } catch (_) {
      if (mounted) setState(() => saveFailed = true);
    }
  }

  void _move(int n) {
    setState(() => _select(n));
    _persist(n);
  }

  void _next() {
    if (scene == _Scene.finish) {
      _persist(0);
      Navigator.pop(context);
      return;
    }
    _move(scene.index + 1);
  }

  Widget _spot(Widget child) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.frostAccentOf(context), width: 2),
      boxShadow: [BoxShadow(color: AppColors.frostAccentOf(context).withValues(alpha: .21), blurRadius: 18)],
    ),
    child: Padding(padding: const EdgeInsets.all(5), child: child),
  );
  Widget _action(String text, IconData icon) => _spot(FilledButton.icon(onPressed: _next, icon: Icon(icon, size: 18), label: Text(text)));
  Widget _exercise() {
    final text = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (scene.index >= _Scene.assign.index && scene.index <= _Scene.done.index) ...[
          Row(
            children: [
              const Icon(Icons.task_alt, size: 18),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('#1   Hide empty minutes', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
              Text(switch (scene) {
                _Scene.reviewer || _Scene.sendReview || _Scene.done => 'Review',
                _ => 'In progress',
              }, style: text.labelMedium),
            ],
          ),
          const Divider(height: 24),
        ],
        switch (scene) {
          _Scene.welcome => const Text(
            'Practice offline with scripted dialogue and simulated tools. No project, model or OpenCode setup needed. Only your place in the tour is saved.',
          ),
          _Scene.scope => const ListTile(
            leading: Icon(Icons.shield_outlined),
            title: Text('Project folder only'),
            subtitle: Text('clock-workshop / duration.py'),
          ),
          _Scene.meter => Center(
            child: _spot(StudioMeter(session: demo, onToggle: _next)),
          ),
          _Scene.board => Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              StudioMeter(session: demo, onToggle: () => setState(() => demo.showTokenCounts = !demo.showTokenCounts)),
              _action('Board', Icons.view_kanban_outlined),
            ],
          ),
          _Scene.create => Center(child: _action('Task', Icons.add)),
          _Scene.assign => const ListTile(title: Text('Owner · Clover'), subtitle: Text('Status · In progress')),
          _Scene.draft => Center(child: _action('Draft message to Clover', Icons.chat_bubble_outline)),
          _Scene.tests => const ListTile(
            leading: Icon(Icons.terminal),
            title: Text('pytest test_duration.py'),
            subtitle: Text('Clock workshop · Simulated project approval'),
          ),
          _Scene.reviewer => Center(
            child: _spot(
              PopupMenuButton<String>(
                tooltip: 'Choose reviewer',
                itemBuilder: (_) => const [PopupMenuItem(value: 'Luna', child: Text('Ask Luna to review'))],
                onSelected: (_) => _next(),
                child: const Padding(
                  padding: EdgeInsets.all(10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [Icon(Icons.rate_review_outlined), SizedBox(width: 8), Text('Draft review'), Icon(Icons.expand_more)],
                  ),
                ),
              ),
            ),
          ),
          _Scene.sendReview => Text(demo.reviewDraft(card), style: const TextStyle(fontFamily: 'monospace')),
          _Scene.build => _spot(
            WaifuModeBar(
              mode: demo.mode,
              pathEnabled: false,
              onChanged: (mode) {
                if (mode == WaifuMode.build) {
                  _next();
                } else {
                  setState(() => hint = 'Choose Build for this repair.');
                }
              },
            ),
          ),
          _Scene.send => Text(task, style: const TextStyle(fontFamily: 'monospace')),
          _Scene.permission => const ListTile(
            leading: Icon(Icons.edit_outlined),
            title: Text('Edit duration.py'),
            subtitle: Text('clock-workshop • One file'),
          ),
          _Scene.undo || _Scene.review => const WaifuWorkStrip(record: edit, name: 'Clover', inSidebar: true),
          _Scene.redo => const Text('duration.py  •  Original\n\nparts.append(f"{minutes}m")', style: TextStyle(fontFamily: 'monospace')),
          _Scene.done => const Text('Luna   ·   Review complete\n\n3,601 s   →   1h 1s\n3,661 s   →   1h 1m 1s'),
          _Scene.memory || _Scene.finish => ListTile(
            leading: const Icon(Icons.bookmark_outline),
            title: Text(scene == _Scene.finish ? 'Saved in practice' : 'Practice lesson'),
            subtitle: const Text('Omit zero-valued minutes from durations.'),
          ),
        },
        if (scene == _Scene.permission || scene == _Scene.tests)
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton(
                onPressed: () => setState(() => hint = 'Denied. Nothing ran. Check the request again, go back or exit the tour.'),
                child: const Text('Deny'),
              ),
              TextButton(onPressed: _next, child: Text(scene == _Scene.tests ? 'Remember for project' : 'Allow file this session')),
              FilledButton(onPressed: _next, child: const Text('Allow once')),
            ],
          ),
        if (scene == _Scene.review) const Padding(padding: EdgeInsets.only(top: 10), child: Text('Simulated tests   •   2 passed')),
        if (hint != null) Text(hint!),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ice = AppColors.frostAccentOf(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final tool = scene.tool;
    final sent = switch (scene) {
      _Scene.permission => task,
      _Scene.undo => 'Approved · Edit duration.py',
      _Scene.done => demo.reviewDraft(card),
      _ => null,
    };
    final action = switch (scene) {
      _Scene.welcome || _Scene.scope => ('Next', Icons.arrow_forward),
      _Scene.assign => ('Save task', Icons.check),
      _Scene.send || _Scene.sendReview => ('Send', Icons.send),
      _Scene.undo => ('Undo', Icons.undo),
      _Scene.redo => ('Redo', Icons.redo),
      _Scene.review => ('Move to review', Icons.arrow_forward_rounded),
      _Scene.done => ('Mark done', Icons.task_alt),
      _Scene.memory => ('Save lesson', Icons.bookmark_add_outlined),
      _Scene.finish => ('Finish', Icons.check_circle_outline),
      _ => null,
    };
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          StudioSky(session: demo),
          if (!loading)
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(18),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: AeroGlass(
                      demo,
                      solid: true,
                      child: Material(
                        type: MaterialType.transparency,
                        child: Padding(
                          padding: const EdgeInsets.all(22),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.school_outlined, color: ice),
                                  const SizedBox(width: 10),
                                  Expanded(child: Text('Practice   /   Clock workshop', style: theme.textTheme.titleMedium)),
                                  if (scene.index > 0)
                                    IconButton(tooltip: 'Restart tour', onPressed: () => _move(0), icon: const Icon(Icons.restart_alt)),
                                  IconButton(tooltip: 'Exit tour', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
                                ],
                              ),
                              LinearProgressIndicator(value: (scene.index + 1) / _Scene.values.length, color: ice),
                              const SizedBox(height: 20),
                              Text('${scene.index + 1} / ${_Scene.values.length}   ${scene.title}', style: theme.textTheme.titleLarge),
                              const SizedBox(height: 18),
                              if (sent != null)
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 16, left: 50),
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                    decoration: BoxDecoration(color: ice.withValues(alpha: .18), borderRadius: BorderRadius.circular(16)),
                                    child: Text(sent),
                                  ),
                                ),
                              TweenAnimationBuilder<double>(
                                key: ValueKey(scene),
                                tween: Tween(begin: 0, end: 1),
                                duration: Duration(
                                  milliseconds: reduced
                                      ? 0
                                      : tool == null
                                      ? 1100
                                      : 2200,
                                ),
                                builder: (context, t, child) {
                                  final fraction = tool == null ? t : ((t - .36) / .64).clamp(0.0, 1.0);
                                  final message = scene.line.characters;
                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      if (tool != null)
                                        WaifuToolLog(
                                          chips: [WaifuToolChip(name: tool, detail: scene.detail!, pending: t < .36, ok: t >= .36)],
                                        ),
                                      Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          CircleAvatar(
                                            backgroundColor: ice.withValues(alpha: .24),
                                            child: Icon(
                                              scene.speaker == 'Clover' ? Icons.local_florist_outlined : Icons.dark_mode_outlined,
                                              color: ice,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  t < 1 ? '${scene.speaker}  ·  ${tool != null && t < .36 ? "Working…" : "Typing…"}' : scene.speaker,
                                                  style: theme.textTheme.titleSmall?.copyWith(color: ice),
                                                ),
                                                const SizedBox(height: 4),
                                                Semantics(
                                                  label: scene.line,
                                                  excludeSemantics: true,
                                                  child: Stack(
                                                    children: [
                                                      Opacity(opacity: 0, child: Text(scene.line)),
                                                      Text('${message.take((fraction * message.length).floor())}${t < 1 ? "▍" : ""}'),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 18),
                                      if (tool == null || t >= .36) child! else const LinearProgressIndicator(),
                                      const SizedBox(height: 18),
                                      Wrap(
                                        alignment: WrapAlignment.spaceBetween,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        spacing: 10,
                                        runSpacing: 8,
                                        children: [
                                          if (scene.index > 0)
                                            TextButton(onPressed: () => _move(scene.index - 1), child: const Text('Back'))
                                          else
                                            const SizedBox.shrink(),
                                          if (action != null && (tool == null || t >= .36)) _action(action.$1, action.$2),
                                        ],
                                      ),
                                    ],
                                  );
                                },
                                child: AeroGlass(
                                  demo,
                                  lit: true,
                                  child: Padding(padding: const EdgeInsets.all(16), child: _exercise()),
                                ),
                              ),
                              if (saveFailed) const Text('Progress could not be saved. You can still finish this tour.'),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
