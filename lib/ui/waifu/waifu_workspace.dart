// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'waifu_guide.dart';

import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/chat_components/chat_components.dart';
import 'package:front_porch_ai/ui/waifu/waifu_board.dart';
import 'package:front_porch_ai/ui/waifu/waifu_aero.dart';
import 'package:front_porch_ai/ui/waifu/waifu_composer.dart';
import 'package:front_porch_ai/ui/waifu/waifu_session_chrome.dart';
import 'package:front_porch_ai/ui/waifu/waifu_session_controller.dart';
import 'package:front_porch_ai/ui/waifu/waifu_sidebar.dart';
import 'package:front_porch_ai/ui/waifu/waifu_scope_badge.dart';
import 'package:front_porch_ai/ui/waifu/waifu_status_line.dart';
import 'package:front_porch_ai/ui/waifu/waifu_transcript.dart';

import 'waifu_task_history.dart';

import 'package:front_porch_ai/ui/waifu/waifu_work_strip.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

class WaifuWorkspace extends StatefulWidget {
  const WaifuWorkspace({
    super.key,
    required this.controller,
    required this.composer,
    required this.board,
    required this.learning,
    required this.toggleBoard,
    required this.changed,
    required this.select,
    required this.discuss,
    required this.openTaskHistory,
    required this.tour,
    required this.send,
    required this.command,
    required this.attachImage,
    required this.acceptImageBytes,
    required this.setPathMode,
    required this.setInteraction,
    required this.onGenSettings,
    required this.openLanguageHelp,
  });
  final WaifuSessionController controller;
  final TextEditingController composer;
  final bool board;
  final bool learning;
  final VoidCallback toggleBoard;
  final VoidCallback changed;
  final ValueChanged<int> select;
  final void Function(WaifuTask, [int?]) discuss;
  final Future<void> Function(WaifuTask) openTaskHistory;
  final Future<void> Function() tour;
  final Future<void> Function() send;
  final Future<void> Function(StudioCommand) command;
  final Future<void> Function() attachImage;
  final Future<void> Function(Uint8List) acceptImageBytes;
  final ValueChanged<WaifuPathMode> setPathMode;
  final ValueChanged<WaifuInteraction> setInteraction;
  final ValueChanged<ChatGenerationSettings> onGenSettings;
  final VoidCallback openLanguageHelp;

  @override
  State<WaifuWorkspace> createState() => _WaifuWorkspaceState();
}

class _WaifuWorkspaceState extends State<WaifuWorkspace> {
  bool _teamOpen = true;
  WaifuTask? _selected;
  double _sidebarWidth = SidebarTokens.widthFromEnvironment();

  @override
  Widget build(BuildContext context) {
    final session = widget.controller.session;
    final c = widget.controller;
    final amber = AppColors.porchAmberOf(context);
    final harness = c.harness;
    final size = MediaQuery.sizeOf(context);
    final studio = widget.board && size.width >= 1060 && size.height >= 730;
    final canSplit = !widget.board && size.width >= 1100;
    final split = canSplit && _teamOpen;
    final teamWidth = (size.width * .19).clamp(240.0, 320.0);
    final rightWidth = split ? _sidebarWidth.clamp(0.0, size.width - teamWidth - 510) : _sidebarWidth;
    final sideReceipt = split && rightWidth >= 280;
    final wide = size.width >= 1250;
    final showBoard = widget.board && (wide || !session.running);
    final receipt = waifuTurnReceiptVisible(lastWrite: session.lastWrite, writes: session.turnWrites)
        ? WaifuWorkStrip(
            inSidebar: sideReceipt,
            record: session.lastWrite ?? session.turnWrites.last,
            name: session.member(session.receiptOwner).name,
            writes: session.turnWrites,
            verifiedPaths: session.turnVerifyPaths,
            onClose: c.dismissReceipt,
            onFullDiff: session.latestPatches.isEmpty ? null : () => openWaifuDiffs(context, session.latestPatches),
          )
        : session.latestPatches.isNotEmpty
        ? TextButton.icon(
            onPressed: () => openWaifuDiffs(context, session.latestPatches),
            icon: const Icon(Icons.difference_outlined),
            label: const Text('Full turn diff'),
          )
        : null;
    final selected = _selected ?? session.tasks.where((t) => t.lane == WaifuLane.review).firstOrNull ?? session.tasks.firstOrNull;
    final board = WaifuBoard(
      session: session,
      changed: widget.changed,
      discuss: widget.discuss,
      openHistory: widget.openTaskHistory,
      selected: selected,
      pick: (task) => setState(() => _selected = task),
    );
    final chat = AeroGlass(
      session,
      child: Column(
        children: [
          if (studio)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 2),
              child: Row(
                children: [
                  Icon(Icons.forum_outlined, size: 18),
                  SizedBox(width: 8),
                  Text('Team chat', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          if (!session.toolsSupported) const WaifuToolsUnsupportedBanner(),
          Expanded(
            child: WaifuTranscript(
              session: session,
              coworker: session.coworker.name,
              onTour: widget.tour,
              rememberAside: (message) {
                final saved = session.rememberAside(message);
                if (saved) widget.changed();
                return saved;
              },
            ),
          ),

          if (!studio && !sideReceipt && receipt != null) receipt,
          WaifuStatusLine(session: session),
          WaifuComposer(
            controller: widget.composer,
            session: session,
            onSend: widget.send,
            onStop: c.abort,
            onRemoveQueued: c.removeQueued,
            onUndo: () => widget.command(StudioCommand.undo),
            onRedo: () => widget.command(StudioCommand.redo),
            canUndo: c.canUndo,
            canRedo: c.canRedo,
            pendingImage: c.pendingImage,
            visionOk: c.visionOk,
            blindReason: c.blindReason,
            onAttach: widget.attachImage,
            onRemoveImage: c.dropImage,
            onDropImage: widget.acceptImageBytes,
          ),
        ],
      ),
    );
    final compact = Column(
      children: [
        if (widget.board || (!split && (canSplit || rightWidth == 0))) WaifuTeamBar(session: session, select: widget.select),
        Expanded(
          child: Row(
            children: [
              if (split)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 0, 10),
                  child: SizedBox(
                    width: teamWidth,
                    child: StudioTeam(
                      key: const Key('waifu-team-panel'),
                      session: session,
                      select: widget.select,
                      controls: WaifuTeamControls(
                        session: session,
                        changed: widget.changed,
                        select: widget.select,
                        onInteraction: widget.setInteraction,
                      ),
                    ),
                  ),
                ),
              if (showBoard) Expanded(flex: 6, child: board),
              if (!showBoard || wide)
                Expanded(
                  flex: widget.board ? 4 : 1,
                  child: Padding(padding: const EdgeInsets.all(10), child: chat),
                ),
              if (!widget.board)
                ChatResizeSidebar(
                  width: rightWidth,
                  onWidth: (w) => setState(() => _sidebarWidth = w),
                  child: WaifuSidebar(
                    changed: widget.changed,
                    session: session,
                    select: widget.select,
                    separateTeam: canSplit,
                    receipt: sideReceipt ? receipt : null,
                    onMode: c.setMode,
                    onPathMode: widget.setPathMode,
                    onInteraction: widget.setInteraction,
                    onToolsOptIn: c.setToolsOptIn,
                    harness: harness,
                    onThemeOverrides: c.setThemeOverrides,
                    onGenSettings: widget.onGenSettings,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        StudioSky(session: session),
        BackdropGroup(
          child: Scaffold(
            backgroundColor: AppColors.backgroundOf(context).withValues(alpha: 0),
            appBar: AppBar(
              backgroundColor: AppColors.surfaceOf(context).withValues(alpha: .68),
              toolbarHeight: 76,
              title: studio ? StudioTitle(session: session) : WaifuSessionChrome(session: session),
              actions: [
                StudioMeter(
                  session: session,
                  onToggle: () {
                    session.showTokenCounts = !session.showTokenCounts;
                    widget.changed();
                  },
                  onCompact: harness == null ? null : () => widget.command(StudioCommand.compact),
                ),
                AeroAction(
                  icon: Icons.auto_awesome,
                  label: 'Atmosphere',
                  press: () async {
                    if (await editAtmosphere(context, session) && mounted) {
                      widget.changed();
                    }
                  },
                ),
                TextButton.icon(
                  onPressed: widget.toggleBoard,
                  icon: Icon(widget.board ? Icons.forum_outlined : Icons.view_kanban_outlined),
                  label: Text(widget.board ? 'Team chat' : 'Board'),
                ),
                PopupMenuButton<StudioCommand>(
                  key: const Key('waifu-guide'),
                  tooltip: 'Tour, commands and memory',
                  icon: Icon(widget.learning ? Icons.auto_stories : Icons.help_outline),
                  onSelected: (v) => widget.command(v),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: StudioCommand.tour, child: Text('Take the tour')),
                    PopupMenuItem(value: StudioCommand.help, child: Text('Slash commands')),
                    PopupMenuItem(value: StudioCommand.approvals, child: Text('Approvals')),
                    PopupMenuItem(value: StudioCommand.memory, child: Text('Project memory')),
                  ],
                ),
                IconButton(
                  key: const Key('waifu-language-help'),
                  tooltip: 'Language help',
                  onPressed: widget.openLanguageHelp,
                  icon: Icon(Icons.translate, color: amber),
                ),
                if (canSplit)
                  IconButton(
                    tooltip: _teamOpen ? 'Hide team' : 'Show team',
                    onPressed: () => setState(() => _teamOpen = !_teamOpen),
                    icon: Icon(_teamOpen ? Icons.group : Icons.group_outlined),
                  ),
                if (!widget.board)
                  IconButton(
                    key: const Key('waifu-toggle-sidebar'),
                    tooltip: 'Toggle Sidebar',
                    onPressed: () => setState(() => _sidebarWidth = _sidebarWidth > 0 ? 0 : SidebarTokens.widthFromEnvironment()),
                    icon: Icon(_sidebarWidth > 0 ? Icons.last_page : Icons.first_page, color: amber),
                  ),
              ],
            ),

            body: studio
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                    child: Row(
                      children: [
                        SizedBox(
                          width: (size.width * .213).clamp(230.0, 360.0),
                          child: StudioTeam(
                            session: session,
                            select: widget.select,
                            controls: WaifuTeamControls(
                              session: session,
                              select: widget.select,
                              changed: widget.changed,
                              onInteraction: widget.setInteraction,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            children: [
                              Expanded(flex: 49, child: board),
                              Expanded(
                                flex: 51,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 14),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(flex: 11, child: chat),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        flex: 10,
                                        child: StudioReview(
                                          session: session,
                                          task: selected,
                                          changed: widget.changed,
                                          receipt: receipt,
                                          openHistory: widget.openTaskHistory,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
                : compact,
            bottomNavigationBar: studio
                ? AeroGlass(
                    session,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                      child: Row(
                        children: [
                          const Icon(Icons.terminal, size: 18),
                          const SizedBox(width: 8),
                          Text('OpenCode  ·  ${session.interaction.name[0].toUpperCase()}${session.interaction.name.substring(1)}'),
                          const Spacer(),
                          WaifuScopeBadge(pathMode: session.pathMode),
                        ],
                      ),
                    ),
                  )
                : null,
          ),
        ),
      ],
    );
  }
}
