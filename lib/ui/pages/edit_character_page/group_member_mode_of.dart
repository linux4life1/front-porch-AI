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
import 'package:front_porch_ai/ui/pages/edit_character_page/group_member_mode.dart';
import 'package:front_porch_ai/utils/utils.dart';

bool _realismAllowed(BuildContext context) {
  try {
    return Provider.of<StorageService>(context, listen: false).realismSettings.realismAllowed;
  } on ProviderNotFoundException {
    return true;
  }
}

GroupMemberMode groupMemberModeOf(
  BuildContext context, {
  required GroupChat group,
  required CharacterCard member,
  required Iterable<CharacterCard> cast,
  required Future<void> Function(GroupMemberValues values) saveValues,
  Future<VoidCallback> Function(GroupMemberValues values)? stageValues,
}) {
  final mid = groupMemberStoreId(member);
  return GroupMemberMode(
    groupName: group.name,
    memberId: mid,
    others: [
      for (final c in cast)
        if (groupMemberStoreId(c) != mid) GroupMemberRef(groupMemberStoreId(c), c.name),
    ],
    scene: groupSceneOf(group),
    values: groupMemberValuesOf(group, mid),
    saveValues: saveValues,
    stageValues: stageValues,
    realismAllowed: _realismAllowed(context),
  );
}

GroupMemberMode? groupMemberModeOfChat(BuildContext context, ChatService chat, CharacterCard member) {
  final group = chat.activeGroup;
  if (group == null) return null;
  final mid = groupMemberStoreId(member);
  final groups = context.read<GroupChatRepository>();
  return groupMemberModeOf(
    context,
    group: group,
    member: member,
    cast: chat.groupCharacters,
    stageValues: (values) => groups.stageMemberValues(group, mid, values),
    saveValues: (values) async {
      final publish = await groups.stageMemberValues(group, mid, values);
      publish();
    },
  );
}
