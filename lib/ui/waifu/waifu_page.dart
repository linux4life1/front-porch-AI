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

import 'dart:async';

import 'waifu_guide.dart';
import 'waifu_practice.dart';

import 'package:front_porch_ai/services/waifu/waifu_reflection.dart';
import 'package:front_porch_ai/services/waifu/waifu_banter.dart';

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/chat_components/chat_components.dart';
import 'package:front_porch_ai/ui/dialogs/model_settings_dialog.dart';
import 'package:front_porch_ai/ui/waifu/waifu_member_model_body.dart';
import 'package:front_porch_ai/ui/waifu/waifu_ask_dialog.dart';
import 'package:front_porch_ai/ui/waifu/waifu_board.dart';
import 'package:front_porch_ai/ui/waifu/waifu_aero.dart';
import 'package:front_porch_ai/ui/waifu/waifu_coworker_face.dart';
import 'package:front_porch_ai/ui/waifu/waifu_language_help.dart';
import 'package:front_porch_ai/ui/waifu/waifu_mcp_bind.dart';
import 'package:front_porch_ai/ui/waifu/waifu_photo_vision.dart';
import 'package:front_porch_ai/ui/waifu/waifu_question_dialog.dart';
import 'package:front_porch_ai/ui/waifu/waifu_composer.dart';
import 'package:front_porch_ai/ui/waifu/waifu_session_chrome.dart';
import 'package:front_porch_ai/ui/waifu/waifu_session_controller.dart';
import 'package:front_porch_ai/ui/waifu/waifu_session_scope.dart';
import 'package:front_porch_ai/ui/waifu/waifu_sidebar.dart';
import 'package:front_porch_ai/ui/waifu/waifu_scope_badge.dart';
import 'package:front_porch_ai/ui/waifu/waifu_status_line.dart';
import 'package:front_porch_ai/ui/waifu/waifu_transcript.dart';

import 'waifu_task_history.dart';

import 'package:front_porch_ai/ui/waifu/waifu_whole_disk_dialog.dart';
import 'package:front_porch_ai/ui/waifu/waifu_work_strip.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/widgets/warm_dialog.dart';

class WaifuPage extends StatefulWidget {
  const WaifuPage({super.key, required this.session, this.harness, this.store});

  final WaifuSession session;
  final WaifuHarness? harness;

  final WaifuStore? store;

  @override
  State<WaifuPage> createState() => _WaifuPageState();
}

class _WaifuPageState extends State<WaifuPage> {
  final _composer = TextEditingController();
  WaifuSessionController? _bound;
  bool _board = false;
  bool _teamOpen = true;
  WaifuTask? _selected;
  void _changed() {
    setState(() {});
    unawaited(_controller.save());
  }

  void _select(int slot) {
    if (_session.running || _session.queued.isNotEmpty) return;
    _cancelBackgroundWork();
    _session.selectMember(slot);
    final live = waifuLibraryCard(context, _session.coworker);
    if (live != null) waifuAdoptCoworker(_session, live);
    _changed();
  }

  void _discuss(WaifuTask task, [int? reviewer]) {
    if (_session.running || _session.queued.isNotEmpty) return;
    if (_composer.text.trim().isNotEmpty || _controller.pendingImage != null) {
      _showError('Send or clear the current draft first.');
      return;
    }
    _select(reviewer ?? task.owner);
    final text = reviewer == null
        ? '${_session.taskPrefix(task)}${task.title}'
        : _session.reviewDraft(task);
    _composer.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    if (MediaQuery.sizeOf(context).width < 1250) setState(() => _board = false);
  }

  Future<void> _openTaskHistory(WaifuTask task) async {
    _cancelBackgroundWork();
    final followUp = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => WaifuTaskHistory(session: _session, task: task),
      ),
    );
    if (mounted && followUp == true) _discuss(task);
  }

  double _sidebarWidth = SidebarTokens.widthFromEnvironment();

  WaifuSession get _session => widget.session;
  WaifuSessionController get _controller => _bound!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final first = _bound == null;
    if (first) {
      _bound = WaifuSessionController(
        session: widget.session,
        store: waifuStoreForContext(context, injected: widget.store),
      )..onError = _showError;
      _controller.addListener(_refresh);
      _composer.addListener(_cancelBanterWhileTyping);
    }
    final supported = _toolsSupportedOf(context);
    if (supported != null) _controller.setToolsSupported(supported);
    unawaited(
      _controller.followLibraryCard(
        waifuLibraryCard(context, _session.coworker, listen: true),
      ),
    );
    if (!first) return;
    _controller.attach(_bindHarness(context));
    final budget = _contextBudgetFor(_session.genSettings);
    if (budget != null) _controller.setContextBudget(budget);
    unawaited(_controller.armMeter(mcpToolCount: _libraryToolCount(context)));
  }

  @override
  void dispose() {
    _cancelBackgroundWork();
    _composer.removeListener(_cancelBanterWhileTyping);
    _composer.dispose();
    _controller.removeListener(_refresh);
    _controller.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  int? _contextBudgetFor(ChatGenerationSettings settings) {
    final StorageService storage;
    try {
      storage = Provider.of<StorageService>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
    final budget = settings.resolveContextSize(storage);
    return budget > 1 ? budget : kWaifuDefaultContextTokens;
  }

  int _libraryToolCount(BuildContext context) {
    if (!_session.mcpOptIn) return 0;
    try {
      final storage = Provider.of<StorageService>(context, listen: false);
      return waifuLoadedToolCardCount(storage.toolsDir);
    } on ProviderNotFoundException {
      return 0;
    } on FileSystemException catch (e) {
      debugPrint('[Waifu] Tool card count failed: $e');
      return 0;
    }
  }

  bool? _toolsSupportedOf(BuildContext context) {
    try {
      final chat = Provider.of<ChatService>(context, listen: false);
      return waifuResolveToolsSupported(
        knownUnsupported: chat.toolCallSupport.name == 'unsupported',
        paused: chat.toolCallingPaused,
      );
    } on ProviderNotFoundException {
      return null;
    }
  }

  Future<void> _attachImage() async {
    final bytes = await pickChatImageAttachment(context);
    if (bytes == null || !mounted) return;
    await _acceptImageBytes(bytes);
  }

  Future<void> _acceptImageBytes(Uint8List bytes) async {
    _controller.holdImage(bytes);
    final vision = await resolveWaifuPhotoVision(context);
    if (vision == null) return;
    _controller.setVision(
      bytes,
      ok: vision.supported,
      blindReason: vision.blindReason,
    );
  }

  WaifuHarness? _bindHarness(BuildContext context) {
    final injected = widget.harness;
    if (injected != null) return injected;
    LLMProvider? provider;
    OpenCodeManager? oc;
    try {
      oc = Provider.of<OpenCodeManager>(context, listen: false);
    } on ProviderNotFoundException {
      /* no-op */
    }
    try {
      provider = Provider.of<LLMProvider>(context, listen: false);
    } on ProviderNotFoundException {
      if (oc == null) return null;
    }
    return waifuBindSessionHarness(
      session: _session,
      provider: provider,
      models: context.read<ModelManager?>(),
      storage: context.read<StorageService?>(),
      manager: oc,
      store: _controller.store,
      onAsk: _ask,
      onQuestion: _askQuestion,
      mcpConfigOf: () => waifuOpenCodeMcpMap(context, optIn: _session.mcpOptIn),
      skillsDirOf: () {
        try {
          return Provider.of<StorageService>(context, listen: false).skillsDir;
        } on ProviderNotFoundException {
          return null;
        }
      },
    );
  }

  Future<WaifuAskDecision> _ask(WaifuAskRequest request) async {
    if (!mounted) return WaifuAskDecision.deny;
    final result = await showWarmDialogOf<WaifuAskDecision>(
      context,
      barrierDismissible: false,
      builder: (_) => WaifuAskDialog(
        request: request,
        name: WaifuStage.of(_session).name,
        portrait: waifuCoworkerFace(context, _session.coworker),
      ),
    );
    return result ?? WaifuAskDecision.deny;
  }

  Future<List<String>> _askQuestion(WaifuQuestionRequest request) async {
    if (!mounted) return const [];
    final result = await showWarmDialogOf<List<String>>(
      context,
      barrierDismissible: false,
      builder: (_) => WaifuQuestionDialog(
        request: request,
        name: WaifuStage.of(_session).name,
        portrait: waifuCoworkerFace(context, _session.coworker),
      ),
    );
    return result ?? const [];
  }

  Future<void> _setPathMode(WaifuPathMode next) async {
    if (_session.pathMode == next) return;
    if (next == WaifuPathMode.wholeDisk) {
      final ok = await showWaifuWholeDiskHonesty(context);
      if (!ok || !mounted) return;
    }
    await _controller.setPathMode(next);
  }

  void _onGenSettings(ChatGenerationSettings next) {
    unawaited(
      _controller.setGenSettings(next, contextBudget: _contextBudgetFor(next)),
    );
  }

  String _langDirOf(BuildContext context) {
    var dir = p.join(_session.folderRoot, kWaifuDotDir, 'lang');
    try {
      final storage = Provider.of<StorageService>(context, listen: false);
      final root = storage.rootPath;
      if (root != null && root.isNotEmpty) {
        dir = p.join(waifuStoreDirectory(root), 'lang');
      }
    } on ProviderNotFoundException {
      /* no-op */
    }
    return dir;
  }

  void _openLanguageHelp() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WaifuLanguageHelp(
          langs: _controller.langs(() => _langDirOf(context)),
          suggested: _session.suggestedLangs,
        ),
      ),
    );
  }

  final _reflection = WaifuReflection();
  final _banter = WaifuBanter();
  int _backgroundGeneration = 0;

  void _cancelBackgroundWork() {
    _backgroundGeneration++;
    _reflection.cancel();
    _banter.cancel();
  }

  void _cancelBanterWhileTyping() {
    if (_composer.text.isNotEmpty) _banter.cancel();
  }

  Future<void> _setInteraction(WaifuInteraction style) {
    _cancelBackgroundWork();
    return _controller.setInteraction(style);
  }

  Future<void> _tour() async {
    if (_session.running || _session.queued.isNotEmpty) {
      _showError('Finish the current task before starting practice.');
      return;
    }
    _cancelBackgroundWork();
    final store = _controller.store;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => WaifuPractice(store: store)),
    );
  }

  void _openModel() {
    if (_session.running || _session.queued.isNotEmpty) return;
    _cancelBackgroundWork();
    showDialog<void>(
      context: context,
      builder: (_) => ModelSettingsDialog(
        team: WaifuTeamScope(session: _session, onChanged: _changed),
      ),
    );
  }

  Future<void> _memory() async {
    _cancelBackgroundWork();
    await showLessons(context, _session, _changed);
    if (mounted) _refresh();
  }

  Future<void> _send() async {
    final text = _composer.text.trim();
    final match = RegExp(r'^/([a-zA-Z][a-zA-Z0-9_-]*)(?:\s+([\s\S]*))?$')
        .firstMatch(text);
    if (match == null && text != '/') {
      _cancelBackgroundWork();
      final generation = _backgroundGeneration;
      final service = context.read<LLMProvider?>()?.activeService;
      final textOnly = _controller.pendingImage == null;
      final sent = await _controller.send(
        text.startsWith('//') ? text.substring(1) : text,
        onAccepted: _composer.clear,
      );
      bool current() =>
          mounted &&
          generation == _backgroundGeneration &&
          identical(service, context.read<LLMProvider?>()?.activeService);
      if (sent && service != null && current()) {
        void learn() {
          if (current() && _session.autoLearn) {
            _reflection.schedule(_session, service, _controller.save, _refresh);
          }
        }

        if (!textOnly ||
            _composer.text.isNotEmpty ||
            !_banter.schedule(
              _session,
              service,
              idle: () =>
                  current() &&
                  _composer.text.isEmpty &&
                  _controller.pendingImage == null &&
                  (ModalRoute.of(context)?.isCurrent ?? true),
              save: _controller.save,
              changed: _refresh,
              finished: learn,
            )) {
          learn();
        }
      }
      return;
    }
    final name = match?.group(1)?.toLowerCase() ?? 'help';
    final cmd = StudioCommand.values.where((c) => c.name == name).firstOrNull;
    final args = match?.group(2) ?? '';
    if (cmd == null || (args.isNotEmpty && cmd != StudioCommand.remember)) {
      _showError(
        'Unknown command or arguments. Use /help or start with // for literal text.',
      );
      return;
    }
    final c = _controller;
    if ((_session.running || _session.queued.isNotEmpty) &&
        !const {
          StudioCommand.help,
          StudioCommand.stop,
          StudioCommand.chat,
          StudioCommand.board,
        }.contains(cmd)) {
      _showError('Wait for the current task to finish.');
      return;
    }
    if (cmd == StudioCommand.undo && !c.canUndo ||
        cmd == StudioCommand.redo && !c.canRedo ||
        cmd == StudioCommand.compact && _session.openCodeSessionId == null) {
      _showError('That action is unavailable for this session.');
      return;
    }
    _composer.clear();
    await _command(cmd, args);
  }

  Future<void> _command(StudioCommand cmd, [String args = '']) async {
    final c = _controller;
    switch (cmd) {
      case StudioCommand.help:
        final selection = await commandGuide(context);
        if (!mounted || selection == null) return;
        if (_composer.text.isNotEmpty) {
          _showError('Clear your draft before inserting a command.');
          return;
        }
        final text =
            '/${selection.name}${selection == StudioCommand.remember ? " " : ""}';
        _composer.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
        setState(() => _board = false);
      case StudioCommand.tour:
        await _tour();
      case StudioCommand.memory:
        await _memory();
      case StudioCommand.learn:
      case StudioCommand.remember:
        _cancelBackgroundWork();
        if (_session.lessons.length >= WaifuLesson.capacity) {
          _showError(
            'Project memory is full. Remove a lesson in /memory first.',
          );
          return;
        }
        final last = _session.transcript.reversed
            .where(
              (m) =>
                  m.kind == WaifuMsgKind.assistant && m.text.trim().isNotEmpty,
            )
            .firstOrNull;
        final note = cmd == StudioCommand.learn
            ? last?.text.trim() ?? ''
            : args;
        final result = await editLesson(context, WaifuLesson('', note));
        if (!mounted) return;
        if (result != null) {
          _session.lessons.add(result);
          _changed();
          _showError('Project lesson saved.');
        } else if (args.isNotEmpty) {
          _composer.text = '/remember $args';
        }
      case StudioCommand.board:
        setState(() => _board = true);
      case StudioCommand.chat:
        setState(() => _board = false);
      case StudioCommand.model:
        _openModel();
      case StudioCommand.plan:
        await c.setMode(WaifuMode.plan);
      case StudioCommand.build:
        await c.setMode(WaifuMode.build);
      case StudioCommand.focus:
      case StudioCommand.pair:
      case StudioCommand.chatty:
        await _setInteraction(WaifuInteraction.values.byName(cmd.name));
      case StudioCommand.stop:
        _cancelBackgroundWork();
        c.abort();
      case StudioCommand.compact:
        _cancelBackgroundWork();
        await c.compact();
      case StudioCommand.undo:
        _cancelBackgroundWork();
        await c.undo();
      case StudioCommand.redo:
        _cancelBackgroundWork();
        await c.redo();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    final c = _controller;
    final amber = AppColors.porchAmberOf(context);
    final harness = c.harness;
    final size = MediaQuery.sizeOf(context);
    final studio = _board && size.width >= 1060 && size.height >= 730;
    final canSplit = !_board && size.width >= 1100;
    final split = canSplit && _teamOpen;
    final teamWidth = (size.width * .19).clamp(240.0, 320.0);
    final rightWidth = split
        ? _sidebarWidth.clamp(0.0, size.width - teamWidth - 510)
        : _sidebarWidth;
    final sideReceipt = split && rightWidth >= 280;
    final wide = size.width >= 1250;
    final showBoard = _board && (wide || !session.running);
    final receipt =
        waifuTurnReceiptVisible(
          lastWrite: session.lastWrite,
          writes: session.turnWrites,
        )
        ? WaifuWorkStrip(
            inSidebar: sideReceipt,
            record: session.lastWrite ?? session.turnWrites.last,
            name: session.member(session.receiptOwner).name,
            writes: session.turnWrites,
            verifiedPaths: session.turnVerifyPaths,
            onClose: c.dismissReceipt,
            onFullDiff: session.latestPatches.isEmpty
                ? null
                : () => openWaifuDiffs(context, session.latestPatches),
          )
        : session.latestPatches.isNotEmpty
        ? TextButton.icon(
            onPressed: () => openWaifuDiffs(context, session.latestPatches),
            icon: const Icon(Icons.difference_outlined),
            label: const Text('Full turn diff'),
          )
        : null;
    final selected =
        _selected ??
        session.tasks.where((t) => t.lane == WaifuLane.review).firstOrNull ??
        session.tasks.firstOrNull;
    final board = WaifuBoard(
      session: session,
      changed: _changed,
      discuss: _discuss,
      openHistory: _openTaskHistory,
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
                  Text(
                    'Team chat',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          if (!session.toolsSupported) const WaifuToolsUnsupportedBanner(),
          Expanded(
            child: WaifuTranscript(
              session: session,
              coworker: session.coworker.name,
              onTour: _tour,
              rememberAside: (message) {
                final saved = session.rememberAside(message);
                if (saved) _changed();
                return saved;
              },
            ),
          ),

          if (!studio && !sideReceipt && receipt != null) receipt,
          WaifuStatusLine(session: session),
          WaifuComposer(
            controller: _composer,
            session: session,
            onSend: _send,
            onStop: c.abort,
            onRemoveQueued: c.removeQueued,
            onUndo: () => _command(StudioCommand.undo),
            onRedo: () => _command(StudioCommand.redo),
            canUndo: c.canUndo,
            canRedo: c.canRedo,
            pendingImage: c.pendingImage,
            visionOk: c.visionOk,
            blindReason: c.blindReason,
            onAttach: _attachImage,
            onRemoveImage: c.dropImage,
            onDropImage: _acceptImageBytes,
          ),
        ],
      ),
    );
    final compact = Column(
      children: [
        if (_board || (!split && (canSplit || rightWidth == 0)))
          WaifuTeamBar(session: session, select: _select),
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
                      select: _select,
                      controls: WaifuTeamControls(
                        session: session,
                        changed: _changed,
                        select: _select,
                        onInteraction: _setInteraction,
                      ),
                    ),
                  ),
                ),
              if (showBoard) Expanded(flex: 6, child: board),
              if (!showBoard || wide)
                Expanded(
                  flex: _board ? 4 : 1,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: chat,
                  ),
                ),
              if (!_board)
                ChatResizeSidebar(
                  width: rightWidth,
                  onWidth: (w) => setState(() => _sidebarWidth = w),
                  child: WaifuSidebar(
                    changed: _changed,
                    session: session,
                    select: _select,
                    separateTeam: canSplit,
                    receipt: sideReceipt ? receipt : null,
                    onMode: c.setMode,
                    onPathMode: _setPathMode,
                    onInteraction: _setInteraction,
                    onToolsOptIn: c.setToolsOptIn,
                    harness: harness,
                    onThemeOverrides: c.setThemeOverrides,
                    onGenSettings: _onGenSettings,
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
            backgroundColor: AppColors.backgroundOf(context)
                .withValues(alpha: 0),
            appBar: AppBar(
              backgroundColor: AppColors.surfaceOf(context)
                  .withValues(alpha: .68),
              toolbarHeight: 76,
              title: studio
                  ? StudioTitle(session: session)
                  : WaifuSessionChrome(session: session),
              actions: [
                StudioMeter(
                  session: session,
                  onToggle: () {
                    session.showTokenCounts = !session.showTokenCounts;
                    _changed();
                  },
                  onCompact: harness == null
                      ? null
                      : () => _command(StudioCommand.compact),
                ),
                AeroAction(
                  icon: Icons.auto_awesome,
                  label: 'Atmosphere',
                  press: () async {
                    if (await editAtmosphere(context, session) && mounted) {
                      _changed();
                    }
                  },
                ),
                TextButton.icon(
                  onPressed: () => setState(() => _board = !_board),
                  icon: Icon(
                    _board ? Icons.forum_outlined : Icons.view_kanban_outlined,
                  ),
                  label: Text(_board ? 'Team chat' : 'Board'),
                ),
                PopupMenuButton<StudioCommand>(
                  key: const Key('waifu-guide'),
                  tooltip: 'Tour, commands and memory',
                  icon: Icon(
                    _reflection.busy ? Icons.auto_stories : Icons.help_outline,
                  ),
                  onSelected: (v) => _command(v),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: StudioCommand.tour,
                      child: Text('Take the tour'),
                    ),
                    PopupMenuItem(
                      value: StudioCommand.help,
                      child: Text('Slash commands'),
                    ),
                    PopupMenuItem(
                      value: StudioCommand.memory,
                      child: Text('Project memory'),
                    ),
                  ],
                ),
                IconButton(
                  key: const Key('waifu-language-help'),
                  tooltip: 'Language help',
                  onPressed: _openLanguageHelp,
                  icon: Icon(Icons.translate, color: amber),
                ),
                if (canSplit)
                  IconButton(
                    tooltip: _teamOpen ? 'Hide team' : 'Show team',
                    onPressed: () => setState(() => _teamOpen = !_teamOpen),
                    icon: Icon(_teamOpen ? Icons.group : Icons.group_outlined),
                  ),
                if (!_board)
                  IconButton(
                    key: const Key('waifu-toggle-sidebar'),
                    tooltip: 'Toggle Sidebar',
                    onPressed: () => setState(
                      () => _sidebarWidth = _sidebarWidth > 0
                          ? 0
                          : SidebarTokens.widthFromEnvironment(),
                    ),
                    icon: Icon(
                      _sidebarWidth > 0 ? Icons.last_page : Icons.first_page,
                      color: amber,
                    ),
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
                            select: _select,
                            controls: WaifuTeamControls(
                              session: session,
                              select: _select,
                              changed: _changed,
                              onInteraction: _setInteraction,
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
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(flex: 11, child: chat),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        flex: 10,
                                        child: StudioReview(
                                          session: session,
                                          task: selected,
                                          changed: _changed,
                                          receipt: receipt,
                                          openHistory: _openTaskHistory,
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.terminal, size: 18),
                          const SizedBox(width: 8),
                          Text(
                            'OpenCode  ·  ${session.interaction.name[0].toUpperCase()}${session.interaction.name.substring(1)}',
                          ),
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
