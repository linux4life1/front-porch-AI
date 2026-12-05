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

import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/database/database.dart' hide AvatarImage, World;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/chat/doors/entry/group_member_rows.dart';
import 'package:front_porch_ai/services/group_chat_repository.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';

const kDirectorCastFloorNote =
    'While you direct, the scene keeps at least two characters. Step back ' 'in with /director off first.';

class CastController {
  CastController(this._door, this._d);

  final CastDoor _door;
  final CastDeps _d;

  ChatSessionState get _session => _d.session;
  CastShellHooks get _h => _d.hooks;
  TurnEngine get _turn => _d.turn();
  SceneGuestState get _state => _door.guests.state;
  List<CharacterCard> get _cast => _session.groupCharacters;

  List<CharacterCard> get fullGroupRoster => fullGroupCharacters(_cast);

  bool speakerIsSoft(CharacterCard speaker) =>
      speaker.isLite || presentSoftMatching(speaker) != null;

  bool get _needsSimEnabled => _d.realism().needsSimEnabled();

  void _seedPromotedNeeds(String mid, FrontPorchExtensions? cleared) {
    final groups = _d.realism().groups;
    if (_needsSimEnabled && mid.isNotEmpty && groups.needsOf(mid).isEmpty) {
      groups.setNeeds(mid, NeedsSimulation.baselinesFromExtensions(cleared));
    }
  }

  bool sceneNameTaken(String name) {
    final wanted = name.trim().toLowerCase();
    return presentSceneNames(
      members: _cast, guests: _state.cards,
    ).contains(wanted);
  }

  CharacterCard? presentSoftMatching(CharacterCard card) {
    final id = _d.characterIdFor(card);
    final name = card.name.trim().toLowerCase();
    for (final c in _cast) {
      if (!c.isLite) continue;
      if (id.isNotEmpty && _d.characterIdFor(c) == id) return c;
      if (c.name.trim().toLowerCase() == name) return c;
    }
    return null;
  }

  bool get canRemoveCastMember => _cast.length > (_h.directing() ? 2 : 1);

  Future<bool> exitGroupMember(
    CharacterCard member, GroupChatRepository groupRepo,
  ) async {
    if (_session.activeGroup == null || _turn.isTurnBusy) return false;
    await commitPendingMemberExit();
    if (_session.activeGroup == null) return false;
    if (!canRemoveCastMember) {
      _door.guests.setStatus(kDirectorCastFloorNote, isError: true);
      return false;
    }
    final stillMember = _cast.any(
      (c) => _d.characterIdFor(c) == _d.characterIdFor(member),
    );
    if (!stillMember) return false;
    final before = _session.messages.length;
    if (!_d.send().speakers.isScenarioFacilitator(member)) {
      await _narrateMemberExit(member, before);
    }
    final memberId = _d.characterIdFor(member);
    final remaining = _cast
        .where((c) => _d.characterIdFor(c) != memberId) .toList();
    if (remaining.length < 2) {
      _door.guests.clearExitUndo();
      await _turn.waitForTurnToSettle();
      if (await _h.removeFromGroup(member, groupRepo)) return true;
    }
    _session.groupManager?.refreshCharacters(remaining);
    _state.pendingMemberExit = member;
    _state.exitUndoMessage =
        (_session.messages.length > before &&
            !_session.messages.last.isUser && _session.messages.last.sender != 'System')
        ? _session.messages.last : null;
    _state.exitUndoOfferName = member.name;
    _state.exitUndoUserStep = false; // UNDO now means this exit
    await _d.saveChat();
    _d.notify();
    return true;
  }

  Future<void> _narrateMemberExit(CharacterCard member, int before) async {
    _session.groupManager?.setNextSpeaker(member);
    _door.entranceDirective =
        'Stage direction (hidden — do NOT quote or copy this text into the ' 'reply): ${member.name} is leaving the conversation now. Write '
        '${member.name}\'s short, in-character goodbye / exit, in their own ' 'voice and words.';
    try {
      await _turn.generate(GenerationMode.normal);
    } catch (e) {
      debugPrint('[Cast] exit narration for ${member.name} failed: $e');
    } finally {
      _door.entranceDirective = null;
    }
    await _door.stage.dropSilentStagedTurn(before);
  }

  Future<void> commitPendingMemberExit() async {
    final member = _state.pendingMemberExit;
    _state.pendingMemberExit = null;
    if (member == null) return;
    final repo = _d.groupRepository();
    if (repo == null || _session.activeGroup == null) return;
    await _h.removeFromGroup(member, repo);
  }

  Future<void> deleteMemberCleanup(
    String charId, String? avatarFilename,
  ) async {
    final groupId = _session.activeGroup?.id;
    await deleteGroupMemberRows(
      db: _d.db, groupsDir: _d.storage.groupsDir, groupId: groupId ?? '', mid: charId, avatarFilename: groupId == null ? null : avatarFilename,
    );
    _h.forgetMember(charId);
    _d.objectives().groupObjectives.remove(charId);
    if (_session.currentSessionId != null) {
      await _d.growthStore().deleteAllFor(
        _session.currentSessionId!, charId, caller: 'cast-removal',
      );
      await moveJournalCards(_session.currentSessionId!, charId, null);
      await _d.growthDesk().refreshCache();
    }
  }

  Future<void> moveJournalCards(
    String sessionId, String fromCharacterId, String? toCharacterId,
  ) async {
    final cards = await _d.journal().cardsFor(sessionId, fromCharacterId);
    for (final card in cards) {
      if (toCharacterId == null) {
        await _d.db.deleteJournalCard(card.id);
      } else {
        await _d.db.updateJournalCard(
          card.id, JournalMemoriesCompanion(
            characterId: drift.Value(toCharacterId), updatedAt: drift.Value(DateTime.now()),
          ),
        );
      }
    }
  }

  Future<void> promoteGuestToFull(CharacterCard member) async {
    if (_session.activeGroup == null) return;
    final live = presentSoftMatching(member) ?? member;
    if (!live.isLite) {
      _door.guests.setStatus('${live.name} is already a full member.');
      return;
    }
    if (_turn.isTurnBusy) {
      _door.guests.setStatus(
        '⚠ Wait for the current reply to finish first.', isError: true,
      );
      return;
    }
    final mid = _d.characterIdFor(live);
    final cleared = cloneFrontPorchTier(live.frontPorchExtensions, lite: false);
    live.frontPorchExtensions = cleared;
    if (live.dbId != null) {
      await _d.db.updateGroupMember(
        GroupMembersCompanion(
          id: drift.Value(live.dbId!), frontPorchExtensions: drift.Value(encodeMemberFrontPorch(cleared)),
        ),
      );
    }
    await _h.reloadGroupRoster();
    _seedPromotedNeeds(mid, cleared);
    _d.graph().seedGroupMemberSwitches();
    if (mid.isNotEmpty) {
      final rel = _d.realism().relationship();
      rel.ensureInterCharacterRelationshipsSeeded(mid);
      for (final other in fullGroupRoster) {
        rel.ensureInterCharacterRelationshipsSeeded(_d.characterIdFor(other));
      }
    }
    await _d.saveChat();
    _door.guests.setStatus('${live.name} is now a full member.');
    _d.notify();
  }

  Future<bool> addLiteMemberToGroup(
    CharacterCard card, {
    bool entrance = true,
  }) async {
    final repo = _d.groupRepository();
    if (repo == null || _session.activeGroup == null) {
      _door.guests.setStatus(
        '⚠ Group support is unavailable right now.', isError: true,
      );
      return false;
    }
    final ok = await _h.addToGroup(card, repo, asLite: true);
    if (!ok) return false;
    if (!entrance) return true;
    final resolved = _cast.firstWhere(
      (c) => c.name == card.name, orElse: () => card,
    );
    await _door.joins.generateMemberEntrance(
      resolved, 'enter the scene naturally, reacting to what is happening',
    );
    return true;
  }
}
