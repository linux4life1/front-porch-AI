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
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/services/waifu/waifu_banter.dart';
import 'package:front_porch_ai/services/waifu/waifu_practice_client.dart';
import 'package:front_porch_ai/services/waifu/waifu_reflection.dart';
import 'package:front_porch_ai/ui/chat_components/chat_components.dart';
import 'package:front_porch_ai/ui/dialogs/model_settings_dialog.dart';
import 'package:front_porch_ai/ui/waifu/waifu_ask_dialog.dart';
import 'package:front_porch_ai/ui/waifu/waifu_coworker_face.dart';
import 'package:front_porch_ai/ui/waifu/waifu_language_help.dart';
import 'package:front_porch_ai/ui/waifu/waifu_mcp_bind.dart';
import 'package:front_porch_ai/ui/waifu/waifu_member_model_body.dart';
import 'package:front_porch_ai/ui/waifu/waifu_photo_vision.dart';
import 'package:front_porch_ai/ui/waifu/waifu_question_dialog.dart';
import 'package:front_porch_ai/ui/waifu/waifu_session_controller.dart';
import 'package:front_porch_ai/ui/waifu/waifu_session_scope.dart';
import 'package:front_porch_ai/ui/waifu/waifu_whole_disk_dialog.dart';
import 'package:front_porch_ai/ui/widgets/warm_dialog.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import 'waifu_guide.dart';
import 'waifu_practice_guide.dart';
import 'waifu_task_history.dart';
import 'waifu_workspace.dart';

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
  late final _practice = switch (widget.harness?.seat.client) {
    WaifuPracticeClient client => client,
    _ => null,
  };

  void _changed() {
    _refresh();
    unawaited(_controller.save());
  }

  void _select(int slot) {
    if (_session.running || _session.queued.isNotEmpty) return;
    _cancelBackgroundWork();
    _session.selectMember(slot);
    final live = _practice == null ? waifuLibraryCard(context, _session.coworker) : null;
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
    final text = reviewer == null ? '${_session.taskPrefix(task)}${task.title}' : _session.reviewDraft(task);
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

  WaifuSession get _session => widget.session;
  WaifuSessionController get _controller => _bound!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final first = _bound == null;
    if (first) {
      _bound = WaifuSessionController(
        session: widget.session,
        store: _practice == null ? waifuStoreForContext(context, injected: widget.store) : null,
        releaseTools: _practice == null ? null : () async {},
      )..onError = _showError;
      _controller.addListener(_refresh);
      _composer.addListener(_cancelBanterWhileTyping);
    }
    if (_practice != null) {
      if (first) {
        _controller.attach(widget.harness!..onAsk = _ask);
        unawaited(_controller.armMeter());
      }
      return;
    }
    final supported = _toolsSupportedOf(context);
    if (supported != null) _controller.setToolsSupported(supported);
    unawaited(_controller.followLibraryCard(waifuLibraryCard(context, _session.coworker, listen: true)));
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
    if (!mounted) return;
    if (_practice case final client? when !_session.running) {
      if (context.getInheritedWidgetOfExactType<PracticeScope>() case final scope?) {
        scope.save(client.checkpoint);
        PracticeGuide.prepare(client, _composer, _board, _controller.canRedo);
      }
    }
    setState(() {});
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(message)));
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
      return waifuResolveToolsSupported(knownUnsupported: chat.toolCallSupport.name == 'unsupported', paused: chat.toolCallingPaused);
    } on ProviderNotFoundException {
      return null;
    }
  }

  Future<void> _attachImage() async {
    if (_practice != null) return _offline();
    final bytes = await pickChatImageAttachment(context);
    if (bytes == null || !mounted) return;
    await _acceptImageBytes(bytes);
  }

  Future<void> _acceptImageBytes(Uint8List bytes) async {
    if (_practice != null) return _offline();
    _controller.holdImage(bytes);
    final vision = await resolveWaifuPhotoVision(context);
    if (vision == null) return;
    _controller.setVision(bytes, ok: vision.supported, blindReason: vision.blindReason);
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
      builder: (_) => WaifuAskDialog(request: request, name: WaifuStage.of(_session).name, portrait: waifuCoworkerFace(context, _session.coworker)),
    );
    return result ?? WaifuAskDecision.deny;
  }

  Future<List<String>> _askQuestion(WaifuQuestionRequest request) async {
    if (!mounted) return const [];
    final result = await showWarmDialogOf<List<String>>(
      context,
      barrierDismissible: false,
      builder: (_) => WaifuQuestionDialog(request: request, name: WaifuStage.of(_session).name, portrait: waifuCoworkerFace(context, _session.coworker)),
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
    unawaited(_controller.setGenSettings(next, contextBudget: _contextBudgetFor(next)));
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

  void _offline() => _showError('This action requires a live project and is unavailable in offline practice.');

  void _openLanguageHelp() {
    if (_practice != null) return _offline();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WaifuLanguageHelp(langs: _controller.langs(() => _langDirOf(context)), suggested: _session.suggestedLangs),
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

  void _openModel() {
    if (_practice != null) return _offline();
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
    final match = RegExp(r'^/([a-zA-Z][a-zA-Z0-9_-]*)(?:\s+([\s\S]*))?$').firstMatch(text);
    if (match == null && text != '/') {
      _cancelBackgroundWork();
      final generation = _backgroundGeneration;
      final service = _practice == null ? context.read<LLMProvider?>()?.activeService : null;
      final textOnly = _controller.pendingImage == null;
      final sent = await _controller.send(text.startsWith('//') ? text.substring(1) : text, onAccepted: _composer.clear);
      bool current() => mounted && generation == _backgroundGeneration && identical(service, context.read<LLMProvider?>()?.activeService);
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
              idle: () => current() && _composer.text.isEmpty && _controller.pendingImage == null && (ModalRoute.of(context)?.isCurrent ?? true),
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
      _showError('Unknown command or arguments. Use /help or start with // for literal text.');
      return;
    }
    final c = _controller;
    if ((_session.running || _session.queued.isNotEmpty) &&
        !const {StudioCommand.help, StudioCommand.stop, StudioCommand.chat, StudioCommand.board}.contains(cmd)) {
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
        final text = '/${selection.name}${selection == StudioCommand.remember ? " " : ""}';
        _composer.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
        setState(() => _board = false);
      case StudioCommand.memory:
        await _memory();
      case StudioCommand.learn:
      case StudioCommand.remember:
        _cancelBackgroundWork();
        if (_session.lessons.length >= WaifuLesson.capacity) {
          _showError('Project memory is full. Remove a lesson in /memory first.');
          return;
        }
        final last = _session.transcript.reversed.where((m) => m.kind == WaifuMsgKind.assistant && m.text.trim().isNotEmpty).firstOrNull;
        final note = cmd == StudioCommand.learn ? last?.text.trim() ?? '' : args;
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
      case StudioCommand.approvals:
        await showWaifuApprovals(context, _session, _changed);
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

  Widget _workspace() => WaifuWorkspace(
    controller: _controller,
    composer: _composer,
    board: _board,
    learning: _reflection.busy,
    toggleBoard: () {
      _board = !_board;
      _refresh();
    },
    changed: _changed,
    select: _select,
    discuss: _discuss,
    openTaskHistory: _openTaskHistory,
    send: _send,
    command: _command,
    attachImage: _attachImage,
    acceptImageBytes: _acceptImageBytes,
    setPathMode: _setPathMode,
    setInteraction: _setInteraction,
    onGenSettings: _onGenSettings,
    openLanguageHelp: _openLanguageHelp,
  );

  @override
  Widget build(BuildContext context) {
    final practice = _practice;
    if (practice == null || PracticeScope.of(context) == null) return _workspace();
    return PracticeGuide(client: practice, board: _board, composer: _composer, canRedo: _controller.canRedo, workspace: _workspace());
  }
}
