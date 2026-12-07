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

import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/utils/utils.dart';

class ChatParticipant {
  final CharacterCard card;

  final bool isHost;

  final bool isSceneGuest;

  /// Whether this speaker can be held for the next turn in the current mode.
  final bool canQueue;

  const ChatParticipant({required this.card, required this.isHost, this.isSceneGuest = false,
    this.canQueue = true});

  String get id => isHost ? card.stableGroupId : groupMemberStoreId(card);

  String get name => card.name;

  bool get realismEnabled => !isLite;

  bool get isLite => isSceneGuest || card.isLite;
}
