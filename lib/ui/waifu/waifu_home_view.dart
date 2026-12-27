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
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/services/services.dart';

import 'waifu_aero.dart';
import 'waifu_practice.dart';

import 'package:front_porch_ai/ui/waifu/waifu_home_atmosphere.dart';
import 'package:front_porch_ai/ui/waifu/waifu_new_porch_card.dart';
import 'package:front_porch_ai/ui/waifu/waifu_new_session_dialog.dart';
import 'package:front_porch_ai/ui/waifu/waifu_page.dart';
import 'package:front_porch_ai/ui/waifu/waifu_project_card.dart';
import 'package:front_porch_ai/ui/waifu/waifu_session_scope.dart';
import 'package:front_porch_ai/ui/waifu/waifu_wizard_page.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

import 'waifu_practice_guide.dart';

class WaifuHomeView extends StatefulWidget {
  const WaifuHomeView({super.key, this.onSitDown, this.lastSession, this.onResume, this.store, this.projects});

  final VoidCallback? onSitDown;
  final WaifuSession? lastSession;
  final VoidCallback? onResume;
  final WaifuStore? store;
  final List<WaifuProject>? projects;

  @override
  State<WaifuHomeView> createState() => _WaifuHomeViewState();
}

class _WaifuHomeViewState extends State<WaifuHomeView> {
  List<WaifuProject> _stored = const [];
  var _routeCurrent = false;
  String? _opening;

  List<WaifuProject> get _projects {
    if (widget.projects != null) return widget.projects!;
    if (widget.lastSession != null) {
      final s = widget.lastSession!;
      return [WaifuProject.snapshot(s, 1)];
    }
    return _stored;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.lastSession != null || widget.projects != null) return;
    final current = ModalRoute.of(context)?.isCurrent ?? true;
    if (current && !_routeCurrent) _load();
    _routeCurrent = current;
  }

  Future<void> _load() async {
    final store = _storeOf();
    if (store == null) return;
    final list = await store.listProjects();
    if (!mounted) return;
    setState(() => _stored = list);
  }

  bool _toolsSupportedOf() {
    try {
      final chat = Provider.of<ChatService>(context, listen: false);
      return waifuResolveToolsSupported(knownUnsupported: chat.toolCallSupport.name == 'unsupported', paused: chat.toolCallingPaused);
    } on ProviderNotFoundException {
      return true;
    }
  }

  WaifuStore? _storeOf() => waifuStoreForContext(context, injected: widget.store);

  void _practice() {
    final store = _storeOf();
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WaifuPractice(store: store)));
  }

  void _startNew({String? folder, CharacterCard? coworker, bool skipProject = false}) {
    if (widget.onSitDown != null && folder == null) {
      widget.onSitDown!();
      return;
    }
    var local = false;
    var label = '';
    try {
      final llm = Provider.of<LLMProvider>(context, listen: false);
      local = llm.isLocal;
      label = local ? 'local Kobold' : 'remote';
    } on ProviderNotFoundException {
      /* no-op */
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WaifuWizardPage(
          isLocalBackend: local,
          backendLabel: label,
          toolsSupported: _toolsSupportedOf(),
          initialFolder: folder,
          initialCoworker: coworker,
          skipProject: skipProject,
          store: _storeOf(),
        ),
      ),
    );
  }

  Future<void> _resume(WaifuProject project) async {
    if (widget.onResume != null) {
      widget.onResume!();
      return;
    }
    if (_opening != null) return;
    setState(() => _opening = project.folderRoot);
    final store = _storeOf();
    WaifuSession session;
    try {
      session =
          await store?.loadSession(project.folderRoot) ??
          WaifuSession(folderRoot: project.folderRoot, coworker: project.coworker, title: project.title);
    } catch (e) {
      debugPrint('[Waifu] Resume failed for ${project.folderRoot}: $e');
      if (!mounted) return;
      setState(() => _opening = null);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text('Could not open ${project.folderName}: $e')));
      return;
    }
    if (!mounted) return;
    setState(() => _opening = null);
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WaifuPage(session: session)));
    _load();
  }

  Future<void> _newInFolder(WaifuProject project) async {
    final choice = await showDialog<WaifuNewSessionChoice>(
      context: context,
      builder: (_) => WaifuNewSessionDialog(project: project),
    );
    if (!mounted || choice == null) return;
    if (choice == WaifuNewSessionChoice.sameCharacter) {
      _startNew(folder: project.folderRoot, coworker: project.coworker, skipProject: true);
      return;
    }
    _startNew(folder: project.folderRoot, skipProject: true);
  }

  @override
  Widget build(BuildContext context) {
    final projects = _projects;
    final ice = AppColors.frostAccentOf(context);
    return WaifuHomeAtmosphere(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(30, 38, 30, 40),
            children: [
              AeroGlass(
                null,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      Icon(Icons.code_rounded, size: 38, color: ice),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(kWaifuCoderName, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                            Text(
                              projects.isEmpty
                                  ? 'Start a coding sit-down with a character from your library.'
                                  : 'Choose a project to pick up where you left off.',
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      if (PracticeScope.of(context) == null)
                        Tooltip(
                          message: 'Clock workshop · Practice without a project or model',
                          child: FilledButton.tonalIcon(
                            key: const Key('waifu-tutorial'),
                            onPressed: _opening == null ? _practice : null,
                            icon: const Icon(Icons.school_outlined),
                            label: const Text('Take the tour'),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 22),
              if (projects.isEmpty)
                practiceTarget(context, WaifuNewPorchCard(onTap: () => _startNew()))
              else ...[
                LayoutBuilder(
                  builder: (ctx, box) {
                    final latest = _card(projects.first, 0);
                    final start = WaifuNewPorchCard(onTap: () => _startNew());
                    if (box.maxWidth < 660) return Column(children: [latest, const SizedBox(height: 12), start]);
                    return Row(
                      children: [
                        Expanded(flex: 3, child: latest),
                        const SizedBox(width: 16),
                        Expanded(flex: 2, child: start),
                      ],
                    );
                  },
                ),
                if (projects.length > 1) ...[
                  const SizedBox(height: 24),
                  AeroGlass(
                    null,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Other projects', style: Theme.of(context).textTheme.titleMedium),
                          for (var i = 1; i < projects.length; i++) ...[const Divider(height: 16), _card(projects[i], i)],
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _card(WaifuProject project, int i) {
    return WaifuProjectCard(
      project: project,
      index: i,
      isNewest: i == 0,
      opening: _opening == project.folderRoot,
      onResume: () => _resume(project),
      onNewSession: () => _newInFolder(project),
      onForget: widget.store == null && widget.lastSession != null
          ? null
          : () async {
              await _storeOf()?.forgetProject(project.folderRoot);
              _load();
            },
    );
  }
}
