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

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;

import 'package:front_porch_ai/database/database.dart' hide AvatarImage, World;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/group_chat_repository.dart';

import 'entry_door.dart';
import 'group_member_rows.dart';

class GroupRoster {
  GroupRoster(this._door, this._d);

  final EntryDoor _door;
  final EntryDeps _d;

  ChatSessionState get _session => _d.session;
  EntryServices get _s => _d.services;
  CastDoor get _cast => _s.cast();
  AppDatabase get _db => _s.db();
  GroupChat? get _activeGroup => _session.activeGroup;
  GroupRealismStore get _groupStore => _s.realism().groups;
  bool get _isTurnBusy => _s.turn().isTurnBusy;
  String _getCharacterIdFromCard(CharacterCard c) => _d.shared.characterIdFor(c);

  bool get _needsSimEnabled => _s.realism().needsSimEnabled();

  Future<String> createGroupMember(String groupId, CharacterCard character, {bool asLite = false}) =>
      insertGroupMemberRow(db: _db, groupsDir: _s.storage.groupsDir, characters: _s.characters()!, groupId: groupId, character: character, asLite: asLite);

  Future<bool> addCharacterToGroup(CharacterCard character, GroupChatRepository groupRepo, {bool asLite = false}) async {
    if (_activeGroup == null || _s.characters() == null) return false;
    if (_isTurnBusy) return false;

    final incomingId = _getCharacterIdFromCard(character);
    final incomingName = character.name.trim().toLowerCase();
    final existingMembers = await groupRepo.getMembersForGroup(_activeGroup!.id);
    final alreadyPresent = existingMembers.any((m) {
      final origin = m.originStableId;
      if (origin != null && origin == incomingId) return true;
      return m.name.trim().toLowerCase() == incomingName;
    });
    if (alreadyPresent) {
      _cast.guests.setStatus('⚠ ${character.name} is already in this chat.', isError: true);
      return false;
    }

    final mid = await createGroupMember(_activeGroup!.id, character, asLite: asLite);

    if (BotCardSnapshot.fromCard(character) case final bot?) {
      _d.sessions().genSettings.groupBots[mid] = bot;
    }
    if (ScenarioCardSnapshot.fromCard(character) case final scenario?) {
      _d.sessions().genSettings.groupScenarios[mid] = scenario;
    }
    await groupRepo.save(_activeGroup!);

    final resolved = <CharacterCard>[];
    final memberRows = await groupRepo.getMembersForGroup(_activeGroup!.id);
    for (final m in memberRows) {
      if (m.avatarFilename != null) {
        final p = path.join(_s.storage.groupsDir.path, _activeGroup!.id, 'avatars', m.avatarFilename!);
        resolved.add(m.toCharacterCard(resolvedImagePath: p));
      } else {
        resolved.add(m.toCharacterCard(resolvedImagePath: ''));
      }
    }
    inheritGroupExpressionAvatars(resolved);
    _session.groupManager?.refreshCharacters(resolved);
    if (!asLite && _needsSimEnabled && _groupStore.needsOf(mid).isEmpty) {
      _groupStore.setNeeds(mid, NeedsSimulation.baselinesFromExtensions(character.frontPorchExtensions));
    }

    _s.graph().seedGroupMemberSwitches();

    debugPrint('[Chat] \u{2795} Added ${character.name} to group ${_activeGroup!.name}');
    _d.notify();
    return true;
  }

  Future<List<CharacterCard>> reloadGroupRoster() async {
    final repo = _door.groupRepository;
    if (_activeGroup == null || repo == null) return const <CharacterCard>[];
    final rows = await repo.getMembersForGroup(_activeGroup!.id);
    final resolved = <CharacterCard>[];
    for (final m in rows) {
      if (m.avatarFilename != null) {
        final p = path.join(_s.storage.groupsDir.path, _activeGroup!.id, 'avatars', m.avatarFilename!);
        resolved.add(m.toCharacterCard(resolvedImagePath: p));
      } else {
        resolved.add(m.toCharacterCard(resolvedImagePath: ''));
      }
    }
    inheritGroupExpressionAvatars(resolved);
    _session.groupManager?.refreshCharacters(resolved);
    return resolved;
  }

  Future<bool> removeCharacterFromGroup(CharacterCard character, GroupChatRepository groupRepo) async {
    if (_activeGroup == null || _s.characters() == null) return false;
    if (_isTurnBusy) return false;

    final charId = _getCharacterIdFromCard(character); // member instance id (mid)

    final beforeRows = await groupRepo.getMembersForGroup(_activeGroup!.id);
    String? removedAvatar;
    for (final m in beforeRows) {
      if (m.id == charId) {
        removedAvatar = m.avatarFilename;
        break;
      }
    }

    await _cast.roster.deleteMemberCleanup(charId, removedAvatar);
    await groupRepo.save(_activeGroup!);

    final resolved = await reloadGroupRoster();

    debugPrint(
      '[Chat] \u{2796} Removed ${character.name} from group '
      '${_activeGroup!.name} (${resolved.length} left)',
    );

    await _d.sessions().save();

    if (resolved.length == 1) {
      await _cast.collapse.collapseGroupToSolo(groupRepo);
      return true;
    }

    _d.notify();
    return true;
  }

  CharacterCard? originLibraryCardFor(CharacterCard member) {
    final lib = _s.characters()?.characters;
    if (lib == null) return null;
    return MemberOriginResolver.resolveForCard(member, lib);
  }

  void inheritGroupExpressionAvatars(List<CharacterCard> members) {
    for (final m in members) {
      if (m.avatarImages != null && m.avatarImages!.isNotEmpty) continue;
      final origin = originLibraryCardFor(m);
      if (origin?.avatarImages != null && origin!.avatarImages!.isNotEmpty) {
        m
          ..avatarImages = List<AvatarImage>.from(origin.avatarImages!)
          ..primeAvatarIndex = origin.primeAvatarIndex;
      }
    }
  }
}
