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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/group_chat_repository.dart';

import 'chat_entry.dart';
import 'entry_cover.dart';
import 'entry_deps.dart';
import 'group_director.dart';
import 'group_entry.dart';
import 'group_fork.dart';
import 'group_member_reads.dart';
import 'group_member_settings.dart';
import 'group_roster.dart';
import 'group_store_migrate.dart';

export 'chat_entry.dart';
export 'entry_cover.dart';
export 'entry_deps.dart';
export 'group_director.dart';
export 'group_entry.dart';
export 'group_fork.dart';
export 'group_member_reads.dart';
export 'group_member_settings.dart';
export 'group_roster.dart';
export 'group_store_migrate.dart';

class EntryDoor {
  EntryDoor(this._d);

  final EntryDeps _d;

  GroupChatRepository? groupRepository;

  bool entrancesInFlight = false;

  final AutoChatBudget autoChat = AutoChatBudget();

  late final EntryCover cover = EntryCover(_d);
  late final ChatEntry chat = ChatEntry(this, _d);
  late final GroupEntry group = GroupEntry(this, _d);
  late final GroupRoster roster = GroupRoster(this, _d);
  late final GroupFork fork = GroupFork(this, _d);
  late final GroupMemberSettings members = GroupMemberSettings(this, _d);
  late final GroupStoreMigrate rekey = GroupStoreMigrate(this, _d);
  late final GroupMemberReads reads = GroupMemberReads(this, _d);
  late final GroupDirector director = GroupDirector(this, _d);

  ChatSessionState get _session => _d.session;
  GroupChat? get _activeGroup => _session.activeGroup;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;

  void refreshActiveCharacterCard(CharacterCard card) {
    if (_activeGroup != null) {
      final i = _groupCharacters.indexWhere((c) => identical(c, card) || (c.dbId != null && c.dbId == card.dbId));
      if (i != -1) {
        final old = _groupCharacters[i];
        if (!identical(old, card) && card.avatarImages == null) {
          card
            ..avatarImages = old.avatarImages
            ..primeAvatarIndex = old.primeAvatarIndex;
        }
        if (!identical(old, card) && card.originLibraryDbId == null && card.originStableId == null) {
          card
            ..originLibraryDbId = old.originLibraryDbId
            ..originStableId = old.originStableId;
        }
        _session.groupManager?.replaceCharacterAt(i, card);
        if (identical(_session.activeCharacter, old)) {
          _session.activeCharacter = card;
        }
      }
    } else if (_session.activeCharacter != null &&
        (_session.activeCharacter!.dbId == null || _session.activeCharacter!.dbId == card.dbId)) {
      _session.activeCharacter = card;
    }
    _d.services.controls().refreshEnjoysLowHygieneFromActiveCharacter();
    unawaited(_d.services.birthdays().ensure());
    _d.notify();
  }

  void forgetMember(String id) {
    final config = _d.sessions().groupConfig;
    _d.services.realism().groups.members.remove(id);
    config.authorNotes.remove(id);
    config.authorNoteStrengths.remove(id);
    config.characterSystemPrompts.remove(id);
    config.characterRAGPriorities.remove(id);
  }
}
