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

import 'dart:convert';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chargen/chat_grounding.dart';
import 'package:front_porch_ai/utils/utils.dart';

class EnhanceContext {
  const EnhanceContext({required this.turns, required this.recap, required this.memoryCards});

  final List<ChatTurn> turns;
  final String recap;
  final List<String> memoryCards;

  int get userTurnCount => turns.where((t) => t.speaker == 'User').length;
}

Future<EnhanceContext> buildEnhanceContext({
  required AppDatabase db,
  required CharacterCard card,
  required String sessionId,
}) async {
  final session = await db.getSessionById(sessionId);
  final recap = session?.summary?.trim() ?? '';

  final cards = await db.getJournalCards(sessionId, card.stableGroupId);
  final memoryCards = cards.map((c) => c.content.trim()).where((c) => c.isNotEmpty).toList();

  final rows = await db.getMessagesForSession(sessionId);
  final turns = <ChatTurn>[];
  for (final m in rows) {
    List<String> swipes;
    try {
      swipes = List<String>.from(jsonDecode(m.swipes) as List);
    } catch (_) {
      continue;
    }
    if (swipes.isEmpty) continue;
    final idx = (m.swipeIndex >= 0 && m.swipeIndex < swipes.length) ? m.swipeIndex : 0;
    final text = ChatMessage(text: swipes[idx], sender: m.sender, isUser: m.isUser).displayText;
    if (text.isEmpty) continue;
    turns.add((speaker: m.isUser ? 'User' : card.name, text: text));
  }

  return EnhanceContext(turns: turns, recap: recap, memoryCards: memoryCards);
}
