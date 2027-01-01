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

// Match the Material theme used by the app shell and its inherited widgets.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart' show StoryClock;
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';

import '../../mood/mood_look.dart';

import '../porch_accordion.dart';
import '../sidebar_reorder.dart';
import 'bond_bars.dart';
import 'inner_life_row.dart';
import 'bond_reads.dart';
import 'bb_line.dart';
import 'character_state_leaves.dart';
import 'time_strip.dart';

class CharacterStateGroup extends StatefulWidget {
  final ChatService chat;
  final bool isGroup;

  final CharacterCard? member;

  final bool initiallyExpanded;
  final ValueChanged<bool>? onExpansionChanged;

  final Key? timeStripKey;

  final MoodLook moodLook;

  final Widget? dragHandle;

  final ValueChanged<int>? onJumpToMessage;

  const CharacterStateGroup({
    super.key,
    required this.chat,
    required this.isGroup,
    this.member,
    required this.initiallyExpanded,
    this.onExpansionChanged,
    this.timeStripKey,
    this.moodLook = MoodLook.off,
    this.dragHandle,
    this.onJumpToMessage,
  });

  @override
  State<CharacterStateGroup> createState() => CharacterStateGroupState();
}

class CharacterStateGroupState extends State<CharacterStateGroup> {
  final _accordionKey = GlobalKey<PorchAccordionState>();

  void expand() => _accordionKey.currentState?.expand();

  void collapse() => _accordionKey.currentState?.collapse();

  CharacterCard? get _groupMember => widget.isGroup ? widget.member : null;

  bool _realismOn(ChatService chat) {
    if (!widget.isGroup) return chat.realismEnabled;
    final member = _groupMember;
    return member != null && chat.isGroupMode && chat.realismEnabledFor(chat.characterIdFor(member));
  }

  String _subtitle(ChatService chat) {
    final time = TimeStrip.timeLabel(chat.timeService.timeOfDay);
    if (widget.isGroup) {
      final member = _groupMember;
      final on = _realismOn(chat);
      if (!on || member == null || member.isLite) {
        return on ? time : 'Realism off · $time';
      }
      final reads = BondReads.member(chat, member);
      final fixated = chat.getFixationForGroupCharacter(member) != null ? ' · 🧠' : '';
      return '${reads.shortTerm.tierName} · ${reads.trust.tierName} · '
          '$time$fixated';
    }
    if (!chat.realismEnabled) return 'Realism off';
    final rel = chat.relationshipService;
    final fixated = rel.activeFixation.isNotEmpty ? ' · 🧠' : '';
    return '${rel.shortTermTierName} · ${rel.trustTierName} · $time$fixated';
  }

  @override
  Widget build(BuildContext context) {
    final chat = widget.chat;
    final member = _groupMember;
    final realismOn = _realismOn(chat);
    final lite = member?.isLite ?? false;
    final card = widget.isGroup ? member : chat.activeCharacter;
    final realismAllowed = realismAllowedOf(context);
    final memberId = member == null ? '' : chat.characterIdFor(member);
    final realismSwitch = chat.realismSwitchFor(memberId);
    final storage = Provider.of<StorageService>(context);
    final clockRunning = StoryClock.isRunning(passageOfTimeEnabled: storage.realismSettings.passageOfTimeDefault);
    final ui = storage.uiSettings;
    final fixation = widget.isGroup
        ? (member == null || lite ? null : chat.getFixationForGroupCharacter(member))
        : (realismOn ? chat.relationshipService.activeFixation : '');
    final visible = <String>[
      if (!realismOn || lite) 'realism_off',
      if (realismOn && !lite) 'bond_bars',
      if (realismOn &&
          !lite &&
          storage.realismSettings.innerLifeEnabled &&
          (!widget.isGroup || memberId.isNotEmpty))
        'inner_life',
      if (realismOn && !lite && fixation != null && fixation.isNotEmpty) 'fixation',
      if (realismOn && !lite) 'needs',
      if (!lite) 'boons_bogies',
      if (chat.objectivesActive && card != null && !lite && chat.ambitionsFor(card).isNotEmpty) 'ambitions',
      if (card != null && !lite) 'pockets',
      if (realismOn || clockRunning) 'time',
    ];
    final ordered = ui.sidebarLeafOrderFor('character_state', visible);
    final pump = ReorderScrollPump.maybeOf(context);

    return PorchAccordion(
      key: _accordionKey,
      id: 'character_state',
      emoji: '🎭',
      title: 'Character State',
      subtitle: _subtitle(chat),
      accent: AppColors.porchTerracottaOf(context),
      initiallyExpanded: widget.initiallyExpanded,
      onExpansionChanged: widget.onExpansionChanged,
      dragHandle: widget.dragHandle,
      trailing: widget.isGroup && (member == null || lite)
          ? null
          : SizedBox(
              height: 24,
              child: FittedBox(
                child: Switch(
                  value: realismSwitch,
                  activeThumbColor: AppColors.porchTerracottaOf(context),
                  onChanged: !realismAllowed || chat.isGenerating
                      ? null
                      : (val) {
                          chat.setMemberRealismEnabled(memberId, val);
                          if (val) _accordionKey.currentState?.expand();
                        },
                ),
              ),
            ),
      child: ReorderableListView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: false,
        proxyDecorator: (child, index, animation) => IgnorePointer(
          child: Material(elevation: 2, shadowColor: Colors.transparent, child: child),
        ),
        itemCount: ordered.length,
        onReorderStart: (_) => pump?.reportDrag(true),
        onReorderEnd: (_) => pump?.reportDrag(false),
        onReorderItem: (from, to) => ui.setSidebarLeafOrder('character_state', _reorderIds(ordered, from, to)),
        itemBuilder: (context, i) => WheelPump(
          key: ValueKey('sidebar-leaf-${ordered[i]}'),
          pump: pump,
          child: Padding(
            padding: EdgeInsets.only(bottom: i == ordered.length - 1 ? 0 : 10),
            child: _part(context, chat, ordered[i], i),
          ),
        ),
      ),
    );
  }

  Widget _part(BuildContext context, ChatService chat, String id, int index) {
    final grip = opaqueReorderHandle(SidebarReorderHandle(index: index));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        grip,
        const SizedBox(width: 6),
        Expanded(child: _portion(context, chat, id)),
      ],
    );
  }

  Widget _portion(BuildContext context, ChatService chat, String id) {
    final realismAllowed = realismAllowedOf(context);
    final member = _groupMember;
    final realismSwitch = chat.realismSwitchFor(member == null ? '' : chat.characterIdFor(member));
    final card = widget.isGroup ? member : chat.activeCharacter;
    switch (id) {
      case 'realism_off':
        return Text(
          member?.isLite ?? false
              ? 'Lite NPC — no realism or needs tracking for this guest.'
              : !realismAllowed
              ? "The Realism Engine is off in Porch Life. This chat's "
                    'own choice is kept.'
              : widget.isGroup && !realismSwitch
              ? 'The Realism Engine is off for ${member?.name ?? 'this '
                            'character'} in this chat — flip the switch to track '
                    'bond, trust, mood, and scene time for them.'
              : realismSwitch
              ? 'Realism starts again when this reply finishes.'
              : 'The Realism Engine is off for this chat — flip the '
                    'switch to track bond, trust, mood, and scene time for '
                    'this character.',
          style: TextStyle(fontSize: 11, color: AppColors.textTertiary(context)),
        );
      case 'bond_bars':
        final card = widget.isGroup ? member : null;
        return Column(children: [
          BondBars(chat: chat, member: card),
          if (!widget.isGroup || card != null)
            MoodBar(
              label: card == null ? chat.characterEmotion : chat.getEmotionForGroupCharacter(card) ?? '',
              intensity: card == null ? chat.emotionIntensity : chat.getEmotionIntensityForGroupCharacter(card) ?? '',
            ),
        ]);
      case 'inner_life':
        final id = widget.isGroup && member != null ? chat.characterIdFor(member) : null;
        final feelings = chat.realism.mood.visibleFeelings(id);
        return InnerLifeRow(
          key: ValueKey((chat.currentSessionId, id, feelings != null)),
          feelings: feelings,
          enabled: chat.realism.mood.switchFor(id),
          onChanged: chat.isTurnBusy ? null : (value) => chat.realism.mood.setInnerLifeSwitch(id, value),
        );
      case 'fixation':
        return widget.isGroup
            ? FixationChip(topic: chat.getFixationForGroupCharacter(member!) ?? '', lifespan: chat.getFixationLifespanForGroupCharacter(member), compact: false)
            : FixationChip(topic: chat.relationshipService.activeFixation, lifespan: chat.relationshipService.fixationLifespan, compact: false);
      case 'needs':
        return NeedsLeaf(chat: chat, member: widget.isGroup ? member : null, pulseInTrouble: widget.moodLook.portraitOn);
      case 'boons_bogies':
        return BbLine(chat: chat, member: widget.isGroup ? member : null, onJumpToMessage: widget.onJumpToMessage);
      case 'ambitions':
        return AmbitionsLeaf(chat: chat, card: card!);
      case 'pockets':
        return PocketsLeaf(chat: chat, card: card!);
      case 'time':
        return TimeLeaf(chat: chat, member: widget.isGroup ? member : null, stripKey: widget.timeStripKey);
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
