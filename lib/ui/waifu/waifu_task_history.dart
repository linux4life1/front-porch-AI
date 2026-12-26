// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:front_porch_ai/services/waifu/waifu_review.dart';
import 'package:front_porch_ai/services/waifu/waifu_session.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

import 'waifu_transcript.dart';
import 'waifu_aero.dart';

class WaifuTaskHistory extends StatefulWidget {
  const WaifuTaskHistory({super.key, required this.session, required this.task});
  final WaifuSession session;
  final WaifuTask task;

  @override
  State<WaifuTaskHistory> createState() => _WaifuTaskHistoryState();
}

class _WaifuTaskHistoryState extends State<WaifuTaskHistory> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final task = widget.task;
    final turns = task.turns;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(task.title),
          actions: [
            TextButton.icon(icon: const Icon(Icons.chat_bubble_outline), label: const Text('Draft follow-up'), onPressed: () => Navigator.pop(context, true)),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Conversation'),
              Tab(text: 'Changes'),
            ],
          ),
        ),
        body: _ReviewPane(
          session: session,
          child: turns.isEmpty
              ? const Center(child: Text('Send a draft from this card to start its history.'))
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: DropdownButton<int>(
                        isExpanded: true,
                        value: _selected ?? turns.length - 1,
                        items: [
                          for (var index = turns.length - 1; index >= 0; index--)
                            DropdownMenuItem(
                              value: index,
                              child: Text('${index + 1}. ${session.member(turns[index].speaker).name} · ${turns[index].review ? "Review" : "Work"}'),
                            ),
                        ],
                        onChanged: (value) => setState(() => _selected = value),
                      ),
                    ),
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final index = _selected ?? turns.length - 1;
                          final turn = turns[index];
                          return TabBarView(
                            key: ValueKey(index),
                            children: [
                              WaifuTranscript(session: session, coworker: session.member(turn.speaker).name, messages: session.taskMessages(turn)),
                              WaifuPatchList(patches: turn.patches),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

void openWaifuDiffs(BuildContext context, List<WaifuPatch> patches) {
  Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Turn changes')),
        body: _ReviewPane(child: WaifuPatchList(patches: patches)),
      ),
    ),
  );
}

class WaifuPatchList extends StatelessWidget {
  const WaifuPatchList({super.key, required this.patches});
  final List<WaifuPatch> patches;

  @override
  Widget build(BuildContext context) {
    final net = patches.any((p) => p.snapshot);
    if (patches.isEmpty) {
      return const Center(child: Text('No full diff captured for this turn.'));
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(net ? 'Net changes captured by OpenCode' : 'Changes reported by individual tools', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        for (final (index, patch) in patches.indexed)
          ListTile(
            leading: const Icon(Icons.difference_outlined),
            title: Text(patch.path),
            subtitle: patch.text.isEmpty
                ? const Text('Text patch unavailable')
                : !net
                ? Text('Tool change ${index + 1}')
                : null,
            trailing: patch.text.isEmpty ? null : const Icon(Icons.chevron_right),
            onTap: patch.text.isEmpty ? null : () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => _WaifuFullPatch(patch: patch))),
          ),
      ],
    );
  }
}

class _WaifuFullPatch extends StatelessWidget {
  const _WaifuFullPatch({required this.patch});
  final WaifuPatch patch;

  @override
  Widget build(BuildContext context) {
    final lines = patch.text.split('\n');
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(fontFamily: 'monospace');
    return Scaffold(
      appBar: AppBar(
        title: Text(patch.path),
        actions: [
          IconButton(
            tooltip: 'Copy full patch',
            icon: const Icon(Icons.copy_outlined),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: patch.text));
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Patch copied.')));
            },
          ),
        ],
      ),
      body: _ReviewPane(
        child: SelectionArea(
          child: ListView.builder(
            itemCount: lines.length,
            itemBuilder: (context, index) {
              final line = lines[index];
              final tone = switch (line) {
                _ when line.startsWith('+++') || line.startsWith('---') || line.startsWith('@@') => AppColors.frostAccentOf(context),
                _ when line.startsWith('+') => AppColors.verifiedAccentOf(context),
                _ when line.startsWith('-') => AppColors.negativeAccentOf(context),
                _ => null,
              };
              return Container(
                color: tone?.withValues(alpha: .12),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                child: Text(line.isEmpty ? ' ' : line, style: style, softWrap: true),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ReviewPane extends StatelessWidget {
  const _ReviewPane({this.session, required this.child});
  final WaifuSession? session;
  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1240),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: AeroGlass(session, solid: true, child: child),
      ),
    ),
  );
}
