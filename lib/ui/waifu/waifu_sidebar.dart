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

import 'waifu_aero.dart';
import 'waifu_board.dart';
import 'waifu_member_model_body.dart';
import 'waifu_team_dynamics.dart';

import 'package:flutter/material.dart';
import 'package:front_porch_ai/services/waifu/waifu_practice_client.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/chat_components/chat_components.dart';

import 'package:front_porch_ai/ui/waifu/waifu_library_tools_tile.dart';
import 'package:front_porch_ai/ui/waifu/waifu_opencode_status.dart';
import 'package:front_porch_ai/ui/waifu/waifu_mode_bar.dart';
import 'package:front_porch_ai/ui/waifu/waifu_todo_list.dart';
import 'package:front_porch_ai/ui/dialogs/dialogs.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

class WaifuSidebar extends StatelessWidget {
  const WaifuSidebar({
    super.key,
    required this.session,
    required this.select,
    required this.onMode,
    this.separateTeam = false,
    required this.changed,
    this.receipt,
    this.onPathMode,
    this.onInteraction,
    this.onToolsOptIn,
    this.harness,
    this.onThemeOverrides,

    this.onGenSettings,
  });

  final WaifuSession session;
  final ValueChanged<int> select;
  final VoidCallback changed;
  final ValueChanged<WaifuMode> onMode;
  final ValueChanged<WaifuPathMode>? onPathMode;
  final ValueChanged<WaifuInteraction>? onInteraction;
  final ValueChanged<bool>? onToolsOptIn;
  final bool separateTeam;
  final Widget? receipt;
  final WaifuHarness? harness;
  WaifuTodos? get todos => harness?.todos;
  final ValueChanged<ChatThemeOverrides>? onThemeOverrides;

  final ValueChanged<ChatGenerationSettings>? onGenSettings;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 10, 10, 10),
      child: AeroGlass(
        session,
        key: const Key('waifu-sidebar'),
        child: Material(
          type: MaterialType.transparency,
          child: ListView(
            padding: const EdgeInsets.all(10),
            children: [
              if (!separateTeam)
                WaifuTeamControls(
                  session: session,
                  changed: changed,
                  select: select,
                  onInteraction: onInteraction,
                ),
              Row(
                children: [
                  Icon(
                    Icons.terminal_rounded,
                    color: AppColors.frostAccentOf(context),
                    size: 19,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Workspace',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: PopupMenuButton<String>(
                      tooltip: 'Studio settings',
                      icon: const Icon(Icons.tune_rounded),
                      key: const Key('waifu-main-settings'),
                      onSelected: (value) => _openSettings(context, value),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'chat',
                          child: SettingsMenuItem(
                            icon: Icons.chat_bubble_outline,
                            label: 'Chat Settings',
                          ),
                        ),
                        PopupMenuItem(
                          enabled: !session.running && session.queued.isEmpty,
                          value: 'model',
                          child: SettingsMenuItem(
                            icon: Icons.groups_outlined,
                            label: 'Team & models',
                          ),
                        ),
                        PopupMenuItem(
                          value: 'ui',
                          child: SettingsMenuItem(
                            icon: Icons.tune_outlined,
                            label: 'UI Settings',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              WaifuModeBar(
                mode: session.mode,
                pathMode: session.pathMode,
                enabled: !session.running,
                onChanged: onMode,
                onPathMode: onPathMode,
              ),
              WaifuLibraryToolsTile(
                session: session,
                onChanged: session.running ? null : onToolsOptIn,
              ),
              const Divider(height: 26),
              Row(
                children: [
                  Icon(
                    Icons.difference_outlined,
                    size: 18,
                    color: AppColors.frostAccentOf(context),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Changes',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  Text(
                    '${session.turnWrites.length}',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (receipt != null)
                receipt!
              else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    session.turnWrites.isEmpty
                        ? 'No edits this turn'
                        : 'Preview dismissed',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              if (todos != null && todos!.items.isNotEmpty) ...[
                const SizedBox(height: SidebarTokens.sectionGap),
                _StudioSection(
                  icon: Icons.checklist_rounded,
                  title: 'Tasks',
                  child: WaifuTodoList(todos: todos!),
                ),
              ],
              const WaifuOpenCodeStatus(),
            ],
          ),
        ),
      ),
    );
  }

  void _openSettings(BuildContext context, String value) {
    if (session.coworker is PracticeCoworker) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Live settings are unavailable in offline practice.'),
        ),
      );
      return;
    }
    switch (value) {
      case 'chat':
        showDialog<void>(
          context: context,
          builder: (_) => ChatSettingsDialog(
            settings: session.genSettings,
            onSave: (next) => onGenSettings?.call(next),
          ),
        );
      case 'model':
        showDialog<void>(
          context: context,
          builder: (_) => ModelSettingsDialog(
            team: WaifuTeamScope(session: session, onChanged: changed),
          ),
        );
      case 'ui':
        showDialog<void>(
          context: context,
          builder: (_) => UiSettingsDialog(
            character: session.coworker,
            themeOverrides: session.themeOverrides,
            onThemeOverrides: (next) => onThemeOverrides?.call(next),
          ),
        );
    }
  }
}

class _WorkReaction extends StatelessWidget {
  const _WorkReaction(this.session);
  final WaifuSession session;

  @override
  Widget build(BuildContext context) {
    final latest = session.transcript.reversed
        .takeWhile((m) => !m.isUser)
        .expand((m) => m.chips.reversed)
        .firstOrNull;
    if (latest == null) return const SizedBox.shrink();
    final (icon, label) = switch (latest) {
      WaifuToolChip(pending: true) when session.running => (
        Icons.psychology_outlined,
        waifuToolDoing(latest.name, latest.detail),
      ),
      WaifuToolChip(pending: true) => (
        Icons.pause_circle_outline,
        'Tool stopped',
      ),
      WaifuToolChip(ok: false) => (
        Icons.sentiment_dissatisfied,
        'Tool reported an error',
      ),
      _ => (Icons.sentiment_satisfied_alt, 'Tool completed'),
    };
    return Tooltip(
      message: label,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.cardOf(context),
        ),
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(icon, color: AppColors.formAccentOf(context), size: 24),
        ),
      ),
    );
  }
}

class _StudioSection extends StatelessWidget {
  const _StudioSection({
    required this.icon,
    required this.title,
    required this.child,
  });
  final IconData icon;
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final accent = AppColors.frostAccentOf(context);
    return Material(
      color: AppColors.surfaceOf(context).withValues(alpha: .38),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: accent.withValues(alpha: .33)),
      ),
      child: ExpansionTile(
        initiallyExpanded: true,
        tilePadding: const EdgeInsets.symmetric(horizontal: 10),
        minTileHeight: 48,
        dense: true,
        leading: Icon(icon, color: accent, size: 18),
        title: Text(
          title,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        childrenPadding: const EdgeInsets.only(bottom: 10),
        children: [child],
      ),
    );
  }
}

class WaifuTeamControls extends StatelessWidget {
  const WaifuTeamControls({
    super.key,
    required this.session,
    required this.select,
    required this.changed,
    this.onInteraction,
  });
  final WaifuSession session;
  final ValueChanged<int> select;
  final VoidCallback changed;
  final ValueChanged<WaifuInteraction>? onInteraction;
  @override
  Widget build(BuildContext context) {
    final card = session.coworker;
    final hasVoice = [
      card.personality,
      card.description,
      card.systemPrompt,
      card.firstMessage,
      card.mesExample,
      card.behaviorInstructions,
    ].any((v) => v.trim().isNotEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StudioRoster(
          session: session,
          select: select,
          reaction: session.interaction == WaifuInteraction.focus
              ? null
              : _WorkReaction(session),
        ),
        if (!hasVoice)
          const Padding(
            padding: EdgeInsets.all(6),
            child: Text(
              'This card has no voice details. Add personality or example dialogue in the library.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12),
            ),
          ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: DropdownButtonFormField<WaifuInteraction>(
            key: ValueKey(session.interaction),
            initialValue: session.interaction,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'Working style',
              isDense: true,
              filled: true,
              fillColor: AppColors.cardOf(context).withValues(alpha: .46),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            items: const [
              DropdownMenuItem(
                value: WaifuInteraction.focus,
                child: Text('Focus · Just the essentials'),
              ),
              DropdownMenuItem(
                value: WaifuInteraction.pair,
                child: Text('Pair · Talk through choices'),
              ),
              DropdownMenuItem(
                value: WaifuInteraction.chatty,
                child: Text('Chatty · Share reactions'),
              ),
            ],
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(fontSize: 13, color: AppColors.textPrimary(context)),
            onChanged: session.running
                ? null
                : (style) {
                    if (style != null) onInteraction?.call(style);
                  },
          ),
        ),
        if (session.roster.length > 1 &&
            session.interaction == WaifuInteraction.chatty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Text(
              'Teammates may chime in between tasks. Uses the shared model.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        if (session.roster.length > 1)
          WaifuTeamDynamics(session: session, changed: changed),
      ],
    );
  }
}
