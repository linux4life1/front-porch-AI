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

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/web/facade/chat_tools/chat_tools_context.dart';

class ChatToolsPockets {
  ChatToolsPockets(this._ctx);

  final ChatToolsContext _ctx;
  ChatService get _chat => _ctx.chat;
  void _notify() => _ctx.notify();

  Future<void> removePocketItem({String? participantId, required String section, required int index}) async {
    final focused = _ctx.focusedParticipant(participantId);
    if (_ctx.isGuestFocus(focused)) return;
    final card = _ctx.growthOwner(participantId)?.card ?? _chat.activeCharacter;
    if (card == null) return;
    final target = switch (section) {
      'worn' => PocketSection.worn,
      'carrying' => PocketSection.carrying,
      'set_aside' => PocketSection.setAside,
      _ => null,
    };
    if (target == null || index < 0) return;
    await _chat.removePocketItem(_chat.characterIdFor(card), section: target, index: index);
    _notify();
  }

  Future<void> addPocketItem({
    String? participantId,
    required String section,
    required String name,
    bool gift = false,
    bool correction = false,
  }) async {
    final focused = _ctx.focusedParticipant(participantId);
    if (_ctx.isGuestFocus(focused)) return;
    final card = _ctx.growthOwner(participantId)?.card ?? _chat.activeCharacter;
    if (card == null) return;
    final target = switch (section) {
      'worn' => PocketSection.worn,
      'carrying' => PocketSection.carrying,
      'set_aside' => PocketSection.setAside,
      _ => null,
    };
    if (target == null || name.trim().isEmpty) return;
    await _chat.addPocketItem(
      _chat.characterIdFor(card),
      section: target,
      name: name,
      gift: gift,
      correction: correction,
    );
    _notify();
  }

  Future<Map<String, dynamic>> belongings(String? ownerId) async {
    final sessionId = _chat.currentSessionId;
    final owners = _chat.cast.where((p) => !p.isLite).toList();
    final owner = owners.where((p) => p.id == ownerId).firstOrNull ?? owners.firstOrNull;
    final rows = <Map<String, dynamic>>[];
    if (sessionId != null && owner != null) {
      for (final card in await _chat.journalStore.cardsFor(sessionId, owner.id)) {
        if (card.category != 'item') continue;
        final (day, _) = JournalStore.stampOf(card);
        rows.add({
          'id': card.id,
          'content': card.content,
          'pinned': card.pinned,
          'storyDay': day,
          'item': JournalPhysics.itemOf(card),
        });
      }
    }
    return {'owner': owner?.id, 'ownerName': owner?.name, 'belongings': rows};
  }
}
