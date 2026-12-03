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

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/story/story_chat_memory.dart';
import 'package:front_porch_ai/utils/character_id.dart';

typedef WorldChatLine = ({int index, int position, String sender, String text});

const int kWorldSkimChunk = 50;

const String kWorldUserMacro = '{{user}}';

class WorldChatRecord {
  WorldChatRecord({
    required this.characterName,
    required this.characterId,
    this.sessionId = '',
    this.lines = const [],
    this.cards = const [],
    this.rings = const [],
    this.objectives = const [],
    this.summary = '',
    this.userName = '',
  });

  final String characterName;

  final String userName;

  final String characterId;
  final String sessionId;
  final List<WorldChatLine> lines;
  final List<JournalMemoryData> cards;
  final List<GrowthRingData> rings;
  final List<Objective> objectives;

  final String summary;

  int get messageCount => lines.length;
  bool get hasChat => lines.isNotEmpty;

  List<List<WorldChatLine>> get chunks => [
    for (var i = 0; i < lines.length; i += kWorldSkimChunk)
      lines.sublist(i, (i + kWorldSkimChunk).clamp(0, lines.length)),
  ];

  StoryChatMemory memory() => StoryChatMemory.place(
    lines: [for (final l in lines) (sessionId: sessionId, position: l.position, text: l.text)],
    cards: cards,
    rings: rings,
    names: {characterId: characterName},
    userName: kWorldUserMacro,
  );

  String objectiveNotes() {
    if (objectives.isEmpty) return '';
    final b = StringBuffer(
      'WHAT $characterName WAS WORKING TOWARD (the chat\'s objectives; '
      'each is true of this chat):\n',
    );
    for (final o in objectives) {
      b.writeln('- ${objectiveLine(o)}');
    }
    return b.toString().trimRight();
  }

  static String objectiveLine(Objective o) {
    final tasks = <String>[];
    try {
      final raw = jsonDecode(o.tasks);
      if (raw is List) {
        for (final t in raw) {
          if (t is! Map) continue;
          final desc = t['description']?.toString().trim() ?? '';
          if (desc.isEmpty) continue;
          tasks.add(t['completed'] == true ? '$desc (done)' : desc);
        }
      }
    } catch (_) { /* no-op */ }
    return '(${o.active ? 'active' : 'done'}) ${o.objective.trim()}'
        '${tasks.isEmpty ? '' : ' — tasks: ${tasks.join(', ')}'}';
  }

  List<WorldChatLine> linesNaming(String title, Iterable<String> aliases, {int max = 40}) {
    final words = {title.trim(), for (final a in aliases) a.trim()}..removeWhere((w) => w.length < 2);
    if (words.isEmpty) return const [];
    final re = RegExp('(?<![\\w])(?:${words.map(RegExp.escape).join('|')})(?![\\w])', caseSensitive: false);
    final out = <WorldChatLine>[];
    for (final l in lines) {
      if (re.hasMatch(l.text)) {
        out.add(l);
        if (out.length >= max) break;
      }
    }
    return out;
  }

  List<String> notesNaming(String title, Iterable<String> aliases) {
    final words = {title.trim(), for (final a in aliases) a.trim()}..removeWhere((w) => w.length < 2);
    if (words.isEmpty) return const [];
    final re = RegExp('(?<![\\w])(?:${words.map(RegExp.escape).join('|')})(?![\\w])', caseSensitive: false);
    return [
      for (final c in cards)
        if (re.hasMatch(c.content)) "$characterName's journal: ${c.content}",
      for (final r in rings)
        if (re.hasMatch(r.content)) '$characterName changed: ${r.content.replaceAll('{{char}}', characterName)}',
      for (final o in objectives)
        if (re.hasMatch('${o.objective} ${o.tasks}')) 'objective ${objectiveLine(o)}',
    ];
  }
}

String worldPersonaToMacro(String text, String userName) {
  final name = userName.trim();
  if (name.isEmpty || text.isEmpty) return text;
  final re = RegExp('(?<![\\w])${RegExp.escape(name)}(?![\\w])', caseSensitive: false);
  return text.replaceAll(re, kWorldUserMacro);
}

Future<WorldChatRecord> loadWorldChatRecord(
  AppDatabase db, {
  required CharacterCard card,
  required String sessionId,
}) async {
  final stableId = stableGroupIdFrom(card.imagePath, card.name);
  if (sessionId.trim().isEmpty) {
    return WorldChatRecord(characterName: card.name, characterId: stableId);
  }
  final msgs = await db.getMessagesForSession(sessionId);
  var userName = '';
  final raw = <({int position, String sender, String text, bool isUser})>[];
  for (final m in msgs) {
    try {
      final swipes = jsonDecode(m.swipes) as List;
      final text = swipes.isEmpty ? '' : swipes[m.swipeIndex.clamp(0, swipes.length - 1)].toString();
      if (text.trim().isEmpty) continue;
      if (m.isUser && userName.isEmpty) userName = m.sender;
      raw.add((position: m.position, sender: m.sender, text: text.trim(), isUser: m.isUser));
    } catch (e) {
      debugPrint('[World] skipped a message that would not parse: $e');
    }
  }
  final lines = <WorldChatLine>[
    for (var i = 0; i < raw.length; i++)
      (
        index: i,
        position: raw[i].position,
        sender: raw[i].isUser ? kWorldUserMacro : worldPersonaToMacro(raw[i].sender, userName),
        text: worldPersonaToMacro(raw[i].text, userName),
      ),
  ];
  final session = await db.getSessionById(sessionId);
  return WorldChatRecord(
    characterName: card.name,
    characterId: stableId,
    sessionId: sessionId,
    lines: lines,
    cards: await db.getJournalCardsForSession(sessionId),
    rings: await db.getGrowthRingsForSession(sessionId),
    objectives: await db.getObjectivesForCharacter(stableId, chatId: sessionId),
    summary: worldPersonaToMacro(session?.summary ?? '', userName),
    userName: userName,
  );
}
