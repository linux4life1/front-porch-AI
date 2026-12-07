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

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/pages/home/open_section_env.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import '../mood/mood_look.dart';
import '../widgets/director_panel.dart';
import '../widgets/director_tools.dart';
import 'character_state/character_state.dart';
import 'journal_memory/journal_memory_group.dart';
import 'porch_accordion.dart';
import 'group_dynamics_section.dart';
import 'sidebar_member_card.dart';
import 'sidebar_reorder.dart';
import 'sidebar_tokens.dart';
import 'story_tools/story_tools.dart';
import '../widgets/chat_turn_builder.dart';
import 'one_shot_eval_row.dart';
import 'tool_calling_pill.dart';
import 'wiki_panel.dart';

class SidebarBody extends StatefulWidget {
  final ChatService chatService;
  final ChatParticipant focused;
  final VoidCallback onSpinRequested;

  final ValueChanged<int> onJumpToMessage;

  final File? Function(String path) resolveCharImage;

  final ValueListenable<TextEditingValue>? draft;

  final VoidCallback? onOpenEditFromEnv;

  const SidebarBody({
    super.key,
    required this.chatService,
    required this.focused,
    required this.onSpinRequested,
    required this.onJumpToMessage,
    required this.resolveCharImage,
    this.draft,
    this.onOpenEditFromEnv,
  });

  @override
  State<SidebarBody> createState() => _SidebarBodyState();
}

class _SidebarBodyState extends State<SidebarBody> {
  static bool _openSectionEnvConsumed = false;
  static int _openSectionEnvRetries = 0;
  static const int _openSectionEnvMaxRetries = 8;

  final _characterStateKey = GlobalKey<CharacterStateGroupState>();
  final _journalAccordionKey = GlobalKey<PorchAccordionState>();
  final _objectivesKey = GlobalKey<PorchAccordionState>();
  final _objectivesHeaderKey = GlobalKey();
  final _timeStripKey = GlobalKey();

  final _scroll = ScrollController();
  final _dragging = ValueNotifier<bool>(false);

  void _pumpOnSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !_dragging.value) return;
    final dy = event.scrollDelta.dy;
    if (dy == 0 || !_scroll.hasClients) return;
    _scroll.position.correctBy(dy);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _dragging.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeApplyOpenSection();
    });
  }

  void _maybeApplyOpenSection() {
    if (_openSectionEnvConsumed || !mounted) return;
    if (!OpenSectionEnv.enabled) {
      _openSectionEnvConsumed = true;
      return;
    }
    final chat = widget.chatService;
    final isGroup = chat.isGroupMode;
    final isLite = widget.focused.isLite;
    final section = OpenSectionEnv.name;

    if (section == OpenSectionEnv.objectives) {
      final ready = _objectivesHeaderKey.currentContext != null && !isLite;
      if (!ready && _openSectionEnvRetries < _openSectionEnvMaxRetries) {
        _openSectionEnvRetries++;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _maybeApplyOpenSection();
        });
        return;
      }
    }

    _openSectionEnvConsumed = true;
    OpenSectionEnv.apply(
      section: section,
      isGroup: isGroup,
      isLite: isLite,
      collapseCharacterState: () => _characterStateKey.currentState?.collapse(),
      collapseJournal: () => _journalAccordionKey.currentState?.collapse(),
      expandCharacterState: () => _characterStateKey.currentState?.expand(),
      expandJournal: () => _journalAccordionKey.currentState?.expand(),
      expandObjectives: () => _objectivesKey.currentState?.expand(),
      journalKey: _journalAccordionKey,
      objectivesKey: _objectivesHeaderKey,
      timeStripKey: _timeStripKey,
      onOpenEdit: widget.onOpenEditFromEnv,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ChatTurnBuilder(
      builder: (context, chat) {
        final storage = Provider.of<StorageService>(context);
        final ui = storage.uiSettings;
        final isGroup = chat.isGroupMode;
        final isLite = widget.focused.isLite;

        final showDirector = isGroup || chat.cast.length > 1;
        final showCharacterState = characterStateAccordionVisible(isLite: isLite, isGroup: isGroup);
        final showObjectives = !isLite && (chat.objectivesActive || OpenSectionEnv.name == OpenSectionEnv.objectives);

        final visibleIds = <String>[
          if (showDirector) 'director',
          'one_shot_eval',
          'tool_calling_pill',
          if (isLite) 'lite_banner',
          'author_note',
          'wiki',
          if (showCharacterState) 'character_state',
          'journal_memory',
          if (showObjectives) 'objectives',
          'story_tools',
        ];
        final ordered = ui.sidebarOrderFor(visibleIds);

        return SidebarReorderLock(
          locked: ui.sidebarLayoutLocked,
          child: ReorderScrollPump(
            dragging: _dragging,
            onWheel: _pumpOnSignal,
            child: ReorderableListView.builder(
              scrollController: _scroll,
              padding: const EdgeInsets.all(12),
              buildDefaultDragHandles: false,
              itemCount: ordered.length,
              onReorderStart: (_) => _dragging.value = true,
              onReorderEnd: (_) => _dragging.value = false,
              onReorderItem: (from, to) => ui.setSidebarOrder(_reorderIds(ordered, from, to)),
              itemBuilder: (context, i) => WheelPump(
                key: ValueKey('sidebar-section-${ordered[i]}'),
                pump: ReorderScrollPump.maybeOf(context),
                child: _section(context, chat, ordered[i], i),
              ),
              proxyDecorator: (child, index, animation) => IgnorePointer(
                child: Material(elevation: 4, shadowColor: Colors.transparent, child: child),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _section(BuildContext context, ChatService chat, String id, int index) {
    final storage = Provider.of<StorageService>(context);
    final ui = storage.uiSettings;
    final isGroup = chat.isGroupMode;
    final isLite = widget.focused.isLite;
    final grip = SidebarReorderHandle(index: index);
    switch (id) {
      case 'director':
        return Consumer<StorageService>(
          builder: (context, storage, _) {
            final delay = storage.ttsSettings.directorDelay;
            chat.directorDelaySec = delay;
            final cast = chat.cast;
            final queued = chat.queuedSpeaker;
            return DirectorPanel(
              directing: chat.observerMode,
              busy: chat.isGenerating || chat.isNarrating,
              delaySeconds: delay,
              onStepOut: () => unawaited(chat.sendMessage('/director')),
              onStepIn: () => unawaited(chat.sendMessage('/director off')),
              onDelayChanged: storage.ttsSettings.setDirectorDelay,
              dragHandle: grip,
              tools: DirectorTools(
                members: [for (final p in cast)
                    if (p.canQueue) (id: p.id, name: p.name),
                ],
                hasUnavailableFacilitators: cast.any((p) => !p.canQueue),
                queuedId: cast
                    .where((p) => identical(p.card, queued))
                    .firstOrNull
                    ?.id,
                goal: chat.directorGoal,
                whispers: chat.directorWhisperRows,
                turnBudget: storage.ttsSettings.directorTurnBudget,
                turnsLeft: chat.autoChatTurnsLeft,
                busy: chat.isGenerating || chat.isNarrating,
                onCue: (id) {
                  final member = cast.where((p) => p.id == id).firstOrNull;
                  if (member == null) return;
                  if (identical(chat.queuedSpeaker, member.card)) {
                    chat.clearQueuedSpeaker();
                  } else {
                    chat.queueSpeaker(member.card);
                  }
                },
                onBeat: (note) => unawaited(chat.sendMessage(note)),
                onGoal: (text) => unawaited(chat.setDirectorGoal(text)),
                onClearWhisper: (id) => unawaited(chat.setDirectorWhisper(id, '')),
                onTurnBudget: (n) => unawaited(storage.ttsSettings.setDirectorTurnBudget(n)),
              ),
            );
          },
        );
      case 'one_shot_eval':
        return OneShotEvalRow(chat: chat, dragHandle: grip);
      case 'tool_calling_pill':
        return ToolCallingPill(chatService: chat, dragHandle: grip);
      case 'lite_banner':
        return LiteNpcBanner(dragHandle: grip);
      case 'author_note':
        return PorchAccordion(
          id: 'author_note',
          emoji: '📝',
          title: "Author's Note",
          subtitle: !chat.authorNoteEnabled
              ? 'off'
              : chat.authorNote.trim().isEmpty
              ? null
              : 'active · strength ${chat.authorNoteStrength}',
          accent: AppColors.porchAmberOf(context),
          initiallyExpanded: ui.sidebarGroupExpanded('author_note', fallback: true),
          onExpansionChanged: (v) => ui.setSidebarGroupExpanded('author_note', v),
          dragHandle: grip,
          child: AuthorNoteSection(chatService: chat),
        );
      case 'wiki':
        return WikiPanel(
          chatService: chat,
          initiallyExpanded: ui.sidebarGroupExpanded('wiki', fallback: true),
          onExpansionChanged: (v) => ui.setSidebarGroupExpanded('wiki', v),
          dragHandle: grip,
        );
      case 'character_state':
        final member = isGroup ? widget.focused.card : null;
        final dynamicsVisible = GroupDynamicsSection.visibleFor(chat, member);
        final state = CharacterStateGroup(
          key: _characterStateKey,
          chat: chat,
          isGroup: isGroup,
          moodLook: MoodLook.of(storage),
          member: member,
          initiallyExpanded: ui.sidebarGroupExpanded('character_state', fallback: true),
          onExpansionChanged: (v) => ui.setSidebarGroupExpanded('character_state', v),
          dragHandle: grip,
          timeStripKey: _timeStripKey,
          onJumpToMessage: widget.onJumpToMessage,
        );
        if (!dynamicsVisible) return state;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            state,
            GroupDynamicsSection(
              chat: chat,
              member: member!,
              initiallyExpanded: ui.sidebarGroupExpanded('group_dynamics', fallback: true),
              onExpansionChanged: (v) => ui.setSidebarGroupExpanded('group_dynamics', v),
            ),
          ],
        );
      case 'journal_memory':
        return JournalMemoryGroup(
          accordionKey: _journalAccordionKey,
          chatService: chat,
          isGroup: isGroup,
          isLite: isLite,
          diaryOwnerId: widget.focused.id,
          diaryOwnerName: widget.focused.name,
          diaryOwnerCard: widget.focused.card,
          onJumpToMessage: widget.onJumpToMessage,
          initiallyExpanded: ui.sidebarGroupExpanded('journal_memory', fallback: false),
          onExpansionChanged: (v) => ui.setSidebarGroupExpanded('journal_memory', v),
          dragHandle: grip,
        );
      case 'objectives':
        return PorchAccordion(
          key: _objectivesKey,
          headerKey: _objectivesHeaderKey,
          id: 'objectives',
          emoji: '🎯',
          title: 'Objectives',
          subtitle: () {
            if (isGroup) return widget.focused.name;
            final goal = chat.primaryObjective?.objective.trim() ?? '';
            return goal.isNotEmpty ? goal : 'auto · expand to steer';
          }(),
          accent: AppColors.porchHoneyOf(context),
          initiallyExpanded: ui.sidebarGroupExpanded('objectives', fallback: false),
          onExpansionChanged: (v) => ui.setSidebarGroupExpanded('objectives', v),
          dragHandle: grip,
          child: isGroup ? GroupObjectivesPanel(chatService: chat, member: widget.focused.card) : ObjectivePanel(chatService: chat),
        );
      case 'story_tools':
        return StoryToolsGroup(
          draft: widget.draft,
          chatService: chat,
          isGroup: isGroup,
          isLite: isLite,
          character: widget.focused.card,
          chaosMember: isGroup ? widget.focused.card : null,
          onSpinRequested: widget.onSpinRequested,
          initiallyExpanded: ui.sidebarGroupExpanded('story_tools', fallback: false),
          onExpansionChanged: (v) => ui.setSidebarGroupExpanded('story_tools', v),
          dragHandle: grip,
        );
    }
    return const SizedBox.shrink();
  }

  List<String> _reorderIds(List<String> ids, int oldIndex, int newIndex) {
    if (oldIndex == newIndex) return ids;
    final out = List.of(ids);
    final item = out.removeAt(oldIndex);
    out.insert(newIndex, item);
    return out;
  }
}
