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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart'
    show AmbitionService, PocketSection, Pockets, visibleNeeds, visibleNeedsFor;
import 'package:front_porch_ai/services/chat/presence_derive.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/dialogs/dialogs.dart' show showPocketItemDialog;
import 'package:front_porch_ai/ui/widgets/widgets.dart';

import 'ambitions_row.dart';
import 'needs_line.dart';
import 'pockets_gate_line.dart';
import 'pockets_row.dart';
import 'presence_word.dart';
import 'time_strip.dart';

class NeedsLeaf extends StatelessWidget {
  const NeedsLeaf({super.key, required this.chat, this.member, this.pulseInTrouble = false});

  final ChatService chat;
  final CharacterCard? member;
  final bool pulseInTrouble;

  @override
  Widget build(BuildContext context) {
    final member = this.member;
    final card = member ?? chat.activeCharacter;
    final vector = member == null ? chat.needsSimulation.vector : chat.getNeedsForGroupCharacter(member);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NeedsLine(chat: chat, member: member),
        if (chat.needsActiveFor(member == null ? '' : chat.characterIdFor(member)) && vector.isNotEmpty) ...[
          const SizedBox(height: 4),
          NeedsGrid(
            needs: member == null
                ? visibleNeeds(vector, card?.frontPorchExtensions?.needsOff ?? const [])
                : visibleNeedsFor(vector, member),
            mini: false,
            crossAxisCount: 2,
            pulseInTrouble: pulseInTrouble,
            enjoysLowHygiene: card?.frontPorchExtensions?.enjoysLowHygiene ?? false,
          ),
        ],
      ],
    );
  }
}

class AmbitionsLeaf extends StatelessWidget {
  const AmbitionsLeaf({super.key, required this.chat, required this.card});

  final ChatService chat;
  final CharacterCard card;

  @override
  Widget build(BuildContext context) => AmbitionsRow(
    ambitions: chat.ambitionsFor(card),
    steps: AmbitionService.activeStepsFrom(chat.getObjectivesForGroupCharacter(card)),
  );
}

class PocketsLeaf extends StatelessWidget {
  const PocketsLeaf({super.key, required this.chat, required this.card});

  final ChatService chat;
  final CharacterCard card;

  @override
  Widget build(BuildContext context) {
    final id = chat.characterIdFor(card);
    final live = chat.pocketsEnabledFor(id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PocketsGateLine(chat: chat, characterId: id, characterName: card.name),
        if (live) ...[
          const SizedBox(height: 4),
          PocketsRow(
            pockets: chat.pocketsFor(id) ?? Pockets(),
            day: chat.storyDayCount,
            onRemove: ({required section, required index}) => chat.removePocketItem(id, section: section, index: index),
            onAdd: ({section}) async {
              final add = await showPocketItemDialog(
                context,
                characterName: card.name,
                initialSection: section ?? PocketSection.carrying,
              );
              if (add == null) return;
              await chat.addPocketItem(
                id,
                section: add.section,
                name: add.name,
                gift: add.gift,
                correction: add.correction,
              );
            },
          ),
        ],
      ],
    );
  }
}

class TimeLeaf extends StatelessWidget {
  const TimeLeaf({super.key, required this.chat, this.member, this.stripKey});

  final ChatService chat;
  final CharacterCard? member;
  final Key? stripKey;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TimeStrip(key: stripKey, chat: chat),
        ListenableBuilder(
          listenable: chat,
          builder: (context, _) {
            final member = this.member;
            if (member != null) return _memberWord(context, member);
            final ext = chat.activeCharacter?.frontPorchExtensions;
            return PresenceWord(
              where: derivePresence(
                occupation: ext?.occupation ?? '',
                hours: ext?.hours ?? '',
                clockMinutes: chat.timeService.clockMinutes,
                weekday: chat.timeService.clock.weekday,
                workDays: ext?.workDays,
                inScene: inSceneForPresence(
                  stance: chat.relationshipService.spatialStance,
                  withUser: chat.relationshipService.withUser,
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _memberWord(BuildContext context, CharacterCard member) {
    final where = chat.realism.presenceWhereForMember(member);
    return PresenceWord(where: where);
  }
}
