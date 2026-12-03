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

import 'package:front_porch_ai/database/database.dart' show GrowthRingData;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/growth_boons_bogies.dart';
import 'package:front_porch_ai/ui/chat_components/sidebar/journal_memory/growth_panel.bb.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/widgets/milestone/milestone.dart';
import 'package:front_porch_ai/ui/widgets/porch_life_needs_gate.dart';

class BbLine extends StatelessWidget {
  const BbLine({super.key, required this.chat, this.member, this.onJumpToMessage});

  final ChatService chat;

  final CharacterCard? member;

  final ValueChanged<int>? onJumpToMessage;

  @override
  Widget build(BuildContext context) {
    final allowed = porchLifeAllowsBbOf(context);
    final member = this.member;
    final memberId = member == null ? '' : chat.characterIdFor(member);
    final on = chat.bbSwitchFor(memberId);
    final accent = AppColors.porchHoneyOf(context);
    final ownerId = _ownerId();
    return MomentsLoader(
      chat: chat,
      ownerId: allowed && on ? ownerId : '',
      builder: (context, moments) => _line(
        context,
        allowed: allowed,
        on: on,
        accent: accent,
        memberId: memberId,
        ownerId: ownerId,
        moments: moments,
      ),
    );
  }

  String _ownerId() {
    final member = this.member;
    if (member != null) return chat.characterIdFor(member);
    final host = chat.activeCharacter;
    return host == null ? '' : chat.characterIdFor(host);
  }

  Widget _line(
    BuildContext context, {
    required bool allowed,
    required bool on,
    required Color accent,
    required String memberId,
    required String ownerId,
    required List<MilestoneView> moments,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.auto_awesome_outlined, size: 14, color: allowed ? accent : AppColors.textTertiary(context)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Boons & Bogies',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: allowed ? AppColors.textPrimary(context) : AppColors.textTertiary(context),
                ),
              ),
            ),
            MomentsUnreadDot(moments: moments),
            SizedBox(
              height: 24,
              child: FittedBox(
                child: Switch(
                  value: on,
                  activeThumbColor: accent,
                  onChanged: !allowed || chat.isGenerating ? null : (on) => chat.setMemberBbEnabled(memberId, on),
                ),
              ),
            ),
          ],
        ),
        if (!allowed)
          Text(
            'Off in Porch Life — this chat keeps its choice for when it '
            'returns.',
            style: TextStyle(fontSize: 11, color: AppColors.textTertiary(context)),
          )
        else if (on) ...[
          _traits(context, ownerId),
          MomentsSection(chat: chat, moments: moments),
        ],
      ],
    );
  }

  Widget _traits(BuildContext context, String ownerId) {
    final rings = ownerId.isEmpty
        ? const <GrowthRingData>[]
        : chat.growthRingsForOwner(ownerId).where((r) => BoonsBogies.isBoonOrBogey(r) && !r.retired).toList();
    if (rings.isEmpty) {
      return Text(
        'No boons or bogies yet — a card kit seeds when a chat opens.',
        style: TextStyle(fontSize: 11, color: AppColors.textTertiary(context)),
      );
    }
    final boons = rings.where(BoonsBogies.isBoon).toList();
    final bogies = rings.where(BoonsBogies.isBogey).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BoonBogeySection(
          title: 'Boons',
          rings: boons,
          chatService: chat,
          characterId: ownerId,
          onJumpToMessage: onJumpToMessage,
        ),
        BoonBogeySection(
          title: 'Bogies',
          trailing: '${bogies.length} of ${BoonsBogies.kMaxActiveBogies}',
          rings: bogies,
          chatService: chat,
          characterId: ownerId,
          onJumpToMessage: onJumpToMessage,
        ),
      ],
    );
  }
}
