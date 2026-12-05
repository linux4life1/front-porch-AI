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

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/chat_message.dart';
import 'package:front_porch_ai/services/chat/milestone_feed.dart';

void main() {
  late AppDatabase db;
  late MilestoneFeed feed;
  List<ChatMessage> currentMessages = const [];
  const sid = 'session-1';
  const cid = 'char-1';

  setUp(() {
    db = AppDatabase.forTesting();
    currentMessages = const [];
    feed = MilestoneFeed(getDb: () => db, getMessages: () => currentMessages);
  });

  tearDown(() async => db.close());

  Future<void> addCard({
    required String content, bool pinned = false, String? intensity, String? kind, int? storyDay, List<int>? positions,
  }) => db.insertJournalCard(
    JournalMemoriesCompanion(
      sessionId: const Value(sid), characterId: const Value(cid), content: Value(content), category: const Value('moment'), pinned: Value(pinned), emotionIntensity: Value(intensity),
      sourceMessageIds: Value(positions == null ? null : jsonEncode(positions)), metadata: Value(
        kind == null && storyDay == null
            ? null : jsonEncode({'storyDay': ?storyDay, 'kind': ?kind}),
      ),
    ),
  );

  test('what joins the feed: a chance narration, the salient cards, a ring and '
      'the achieved objectives', () async {
    final messages = [
      ChatMessage(text: 'hi', sender: 'User', isUser: true), ChatMessage(
        text: '[🎰 CHANCE TIME! A stranger knocks.]', sender: 'System', isUser: false, metadata: {'is_chance_time_narration': true},
      ),
    ];
    currentMessages = messages;
    final entries = await feed.entriesFor(sessionId: sid, characterId: cid);
    expect(entries.single.kind, 'chance');
    expect(entries.single.text, 'A stranger knocks.');
    expect(entries.single.position, 1);

    // Each block reads only its own rows: the transcript is cleared before the
    // card block, and the ring/objective block reads a session the cards are
    // not in.
    currentMessages = const [];
    await addCard(content: 'pinned one', pinned: true, storyDay: 1);
    await addCard(content: 'strong one', intensity: 'strong', storyDay: 1);
    await addCard(content: 'dream one', kind: 'dream', storyDay: 2);
    await addCard(content: 'mild filler', intensity: 'mild');
    final cardEntries = await feed.entriesFor(sessionId: sid, characterId: cid);
    expect(cardEntries.map((e) => e.text), [
      'pinned one', 'strong one', 'dream one',
    ]);
    expect(cardEntries.map((e) => e.kind), ['memory', 'memory', 'dream']);

    const otherSession = 'session-2';

    // 2026-10-16, objectives that keep up: the goal sync can finish a goal
    // whose leftover steps the story made moot, and let a goal go whose steps
    // all happened to be ticked. The recorded ending decides, not the steps.
    Future<void> ended(String id, String text, String status, bool allDone) =>
        db
            .into(db.objectives) .insert(
              ObjectivesCompanion(
                id: Value(id), characterId: const Value(cid), chatId: const Value(otherSession), objective: Value(text), active: const Value(false), status: Value(status), tasks: Value(
                  jsonEncode([
                    {'description': 'a', 'completed': true}, {'description': 'b', 'completed': allDone},
                  ]),
                ),
              ),
            );
    await ended('o3', 'win the fair', 'done', false);
    await ended('o4', 'learn the fiddle', 'overtaken', true);
    final endingEntries = await feed.entriesFor(
      sessionId: otherSession, characterId: cid,
    );
    expect(endingEntries.map((e) => e.text), [
      'Objective achieved: win the fair',
    ]);

    await db.insertGrowthRing(
      GrowthRingsCompanion(
        id: const Value('r1'), sessionId: const Value(otherSession), characterId: const Value(cid), content: const Value('learned to trust again'), category: const Value('trait'),
      ),
    );
    await db
        .into(db.objectives) .insert(
          ObjectivesCompanion(
            id: const Value('o1'), characterId: const Value(cid), chatId: const Value(otherSession), objective: const Value('teach him to sail'), active: const Value(false), tasks: Value(
              jsonEncode([
                {'description': 'a', 'completed': true}, {'description': 'b', 'completed': true},
              ]),
            ),
          ),
        );
    await db
        .into(db.objectives) .insert(
          ObjectivesCompanion(
            id: const Value('o2'), characterId: const Value(cid), chatId: const Value(otherSession), objective: const Value('still going'), active: const Value(true), tasks: const Value('[]'),
          ),
        );
    final goalEntries = await feed.entriesFor(
      sessionId: otherSession, characterId: cid,
    );
    expect(goalEntries.map((e) => e.kind).toSet(), {'ring', 'objective'});
    expect(
      goalEntries.map((e) => e.text), containsAll([
        'learned to trust again', 'Objective achieved: teach him to sail',
      ]),
    );
  });

  test('ordering follows story position via receipts', () async {
    await addCard(
      content: 'late moment', pinned: true, storyDay: 3, positions: [40],
    );
    await addCard(
      content: 'early moment', pinned: true, storyDay: 1, positions: [5],
    );
    final messages = [
      for (int i = 0; i < 20; i++)
        ChatMessage(text: 'm$i', sender: 'User', isUser: true),
    ];
    messages[10] = ChatMessage(
      text: '[🎰 CHANCE TIME! Mid-story strike.]', sender: 'System', isUser: false, metadata: {'is_chance_time_narration': true},
    );
    currentMessages = messages;
    final entries = await feed.entriesFor(sessionId: sid, characterId: cid);
    expect(entries.map((e) => e.text), [
      'early moment', 'Mid-story strike.', 'late moment',
    ]);
  });
}
