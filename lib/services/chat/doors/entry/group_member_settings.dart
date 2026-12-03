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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';

import 'entry_door.dart';

class GroupMemberSettings {
  GroupMemberSettings(this._door, this._d);

  final EntryDoor _door;
  final EntryDeps _d;

  ChatSessionState get _session => _d.session;
  EntryServices get _s => _d.services;
  SessionStore get _store => _d.sessions();
  GroupSessionConfig get _group => _store.groupConfig;
  GroupChat? get _activeGroup => _session.activeGroup;
  RealismScope get _scope => _s.realism();
  GroupRealismStore get _groupStore => _scope.groups;
  NsfwService get _nsfwService => _scope.nsfw();
  String _getCharacterIdFromCard(CharacterCard c) => _d.shared.characterIdFor(c);

  bool get groupRagEnabled => _group.ragEnabled;

  int get groupRetrievalCount => _group.retrievalCount;

  double get groupMemoryBudgetPercent => _group.memoryBudgetPercent;

  void setGroupRAGEnabled(bool value) {
    if (_activeGroup == null) return;
    _group.ragEnabled = value;
    _d.notify();
  }

  void setGroupRetrievalCount(int value) {
    if (_activeGroup == null) return;
    _group.retrievalCount = value;
    _d.notify();
  }

  void setGroupMemoryBudgetPercent(double value) {
    if (_activeGroup == null) return;
    _group.memoryBudgetPercent = value;
    _d.notify();
  }

  bool get isGroupTurnOrderRandom => _activeGroup?.turnOrder == TurnOrder.random;

  bool get isGroupNsfwEnabled => _nsfwService.nsfwCooldownEnabled;

  bool afterglowRunsFor(CharacterCard member) =>
      _s.storage.realismSettings.afterglowEnabled &&
      (_activeGroup == null
          ? _nsfwService.storedNsfwCooldownEnabled
          : _groupStore.afterglowOnFor(_getCharacterIdFromCard(member)));

  Future<void> setMemberAfterglowEnabled(CharacterCard member, bool on) async {
    if (_activeGroup == null) return;
    if ((member.frontPorchExtensions?.afterglowEnabled ?? true) == on) return;
    _s.graph().seedGroupMemberSwitches();
    member.frontPorchExtensions = (member.frontPorchExtensions ?? FrontPorchExtensions()).copyWith(
      afterglowEnabled: on,
    );
    await _s.controls().persistGroupMemberExtensions(memberId: _getCharacterIdFromCard(member));
  }

  Future<void> setMemberPocketsDefault(CharacterCard member, bool on) async {
    if (_activeGroup == null) return;
    if ((member.frontPorchExtensions?.pocketsEnabled ?? true) == on) return;
    member.frontPorchExtensions = (member.frontPorchExtensions ?? FrontPorchExtensions()).copyWith(pocketsEnabled: on);
    await _s.controls().persistGroupMemberExtensions(memberId: _getCharacterIdFromCard(member));
  }

  Future<void> setGroupTurnOrder(bool random, List<CharacterCard>? customOrder) async {
    final group = _activeGroup;
    if (group == null) return;
    group.turnOrder = random ? TurnOrder.random : TurnOrder.roundRobin;
    if (!random && customOrder != null && customOrder.isNotEmpty) {
      _session.groupManager?.refreshCharacters(customOrder);
    }
    _session.groupManager?.resetTurnState(); // fresh pointer so the order starts at #1
    await _door.groupRepository?.save(group);
    await _store.save();
    _d.notify();
  }

  String getAuthorNoteForGroupCharacter(CharacterCard c) {
    if (_activeGroup == null) return '';
    final id = _getCharacterIdFromCard(c);
    return _group.authorNotes[id] ?? '';
  }

  int getAuthorNoteStrengthForGroupCharacter(CharacterCard c) {
    if (_activeGroup == null) return _store.authorNoteStrength;
    final id = _getCharacterIdFromCard(c);
    return _group.authorNoteStrengths[id] ?? _store.authorNoteStrength;
  }

  void setAuthorNoteForGroupCharacter(CharacterCard c, String note, {int? strength}) {
    if (_activeGroup == null) return;
    final id = _getCharacterIdFromCard(c);
    final trimmed = note.trim();

    if (trimmed.isEmpty) {
      _group.authorNotes.remove(id);
      _group.authorNoteStrengths.remove(id);
    } else {
      _group.authorNotes[id] = trimmed;
      final effectiveStrength = strength ?? _store.authorNoteStrength;
      _group.authorNoteStrengths[id] = effectiveStrength;
    }

    _store.save();
    _d.notify();
  }

  String getSystemPromptForGroupCharacter(CharacterCard c) {
    if (_activeGroup == null) return '';
    final id = _getCharacterIdFromCard(c);
    return _group.characterSystemPrompts[id] ?? '';
  }

  void setSystemPromptForGroupCharacter(CharacterCard c, String prompt) {
    if (_activeGroup == null) return;
    final id = _getCharacterIdFromCard(c);
    final trimmed = prompt.trim();

    if (trimmed.isEmpty) {
      _group.characterSystemPrompts.remove(id);
    } else {
      _group.characterSystemPrompts[id] = trimmed;
    }

    _store.save();
    _d.notify();
  }
}
