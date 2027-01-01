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

import 'package:front_porch_ai/services/chat/inner_life.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/group_turn_manager.dart';
import 'package:front_porch_ai/utils/character_id.dart';

class ChatSessionState {
  ChatSessionState({this._onChatOpened});

  final void Function(String id)? _onChatOpened;

  bool innerLifeSwitch = true;
  InnerLife innerLife = const InnerLife.empty();

  final List<ChatMessage> messages = [];

  CharacterCard? activeCharacter;

  /// The card whose turn is running, set by the turn engine for every mode
  /// (group, 1:1 and a scene guest's turn). Null between turns.
  CharacterCard? turnSpeaker;

  GroupTurnManager? groupManager;

  String? _currentSessionId;

  String? get currentSessionId => _currentSessionId;
  set currentSessionId(String? id) {
    if (id == _currentSessionId) return;
    _currentSessionId = id;
    innerLifeSwitch = true;
    if (id != null) _onChatOpened?.call(id);
  }

  GroupChat? get activeGroup => groupManager?.activeGroup;

  List<CharacterCard> get groupCharacters => groupManager?.characters ?? const <CharacterCard>[];

  String characterIdFor(CharacterCard card) {
    if (activeGroup != null && _isGroupRosterCard(card)) {
      return groupMemberStoreId(card);
    }
    return card.stableGroupId;
  }

  bool _isGroupRosterCard(CharacterCard card) {
    for (final c in groupCharacters) {
      if (identical(c, card)) return true;
      if (card.dbId != null && card.dbId == c.dbId) return true;
    }
    return false;
  }

  String ragCharacterId() {
    final group = activeGroup;
    if (group != null) return 'group_${group.id}';
    final host = activeCharacter;
    if (host == null) return "unknown";
    return characterIdFor(host);
  }
}
