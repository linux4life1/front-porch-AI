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
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/pages/edit_character_page.dart';
import 'package:front_porch_ai/ui/pages/edit_character_page/edit_character_page.dart' show GroupMemberMode;
import 'package:front_porch_ai/ui/widgets/porch_snack_bar.dart';

Future<CharacterCard?> editGroupMemberCard(
  BuildContext context,
  CharacterCard member,
  String memberId, {
  required GroupMemberMode mode,
}) async {
  final database = liveDatabase(context);
  final chat = Provider.of<ChatService>(context, listen: false);
  final afterglowBefore = member.frontPorchExtensions?.afterglowEnabled ?? true;
  final edited = await Navigator.of(context).push<CharacterCard>(
    MaterialPageRoute(
      builder: (_) => EditCharacterPage(
        character: member,
        member: mode,
        allowAvatarChange: false,
        popWithCardOnSave: true,
        onSaveOverride: (card) async {
          final before = liveMemberAfterglow(chat, card..dbId = memberId, afterglowBefore);
          await saveGroupMemberCard(database, card);
          if (isOpenGroupMember(chat, card)) {
            chat.refreshActiveCharacterCard(card);
            await settleMemberAfterglow(chat, card, before);
          }
        },
      ),
    ),
  );
  if (edited != null && context.mounted) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(porchSnackBar(context, '“${edited.name}” updated in this group.'));
  }
  return edited;
}
