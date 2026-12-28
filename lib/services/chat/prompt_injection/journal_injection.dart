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
import 'package:front_porch_ai/services/chat/chat.dart';
import 'story_when.dart';
import 'package:front_porch_ai/services/memory_service.dart';

class JournalInjection {
  final JournalStore store;
  final String? Function() getSessionId;
  final String Function() getCurrentEmotion;

  final int Function() getCurrentStoryDay;
  final DateTime Function() getStoryStartDate;

  final ChatMessage? Function(int position)? getMessageAt;

  JournalInjection({
    required this.store,
    required this.getSessionId,
    required this.getCurrentEmotion,
    required this.getCurrentStoryDay,
    required this.getStoryStartDate,
    this.getMessageAt,
  });

  static const int kHotSetTokenBudget = 600;

  Future<
    ({String text, Set<int> expandedPositions, List<String> injectedContents})
  >
  buildJournalBlock({
    required String characterId,
    required String characterName,
    required String userName,
    String queryText = '',
    String lastWords = '',
    int messageCount = 0,
    bool Function(JournalMemoryData card)? cardVisible,
  }) async {
    const empty = (
      text: '',
      expandedPositions: <int>{},
      injectedContents: <String>[],
    );
    final sessionId = getSessionId();
    if (sessionId == null || characterId.isEmpty) return empty;

    final today = getCurrentStoryDay();
    var cards = [
      for (final c in await store.cardsFor(sessionId, characterId))
        cooledForStoryDay(c, today),
    ];
    final gate = cardVisible;
    if (gate != null) {
      // Presence: a card whose cited scene is known-missed never serves.
      cards = [
        for (final c in cards)
          if (gate(c)) c,
      ];
    }
    if (cards.isEmpty) return empty;

    final currentEmotion = getCurrentEmotion();

    List<double>? queryVector;
    final embed = store.embedText;
    if (embed != null && queryText.trim().isNotEmpty) {
      queryVector = await embed(queryText);
      if (queryVector != null && queryVector.isEmpty) queryVector = null;
    }

    final pinned = cards.where((c) => c.pinned).toList();
    final hot =
        cards.where((c) => !c.pinned && JournalPhysics.isHot(c)).toList()
          ..sort((a, b) {
            final byKey = JournalPhysics.hotSortKey(
              b,
              currentEmotion,
            ).compareTo(JournalPhysics.hotSortKey(a, currentEmotion));
            return byKey != 0 ? byKey : b.createdAt.compareTo(a.createdAt);
          });

    final coldCards = cards.where((c) => !JournalPhysics.isHot(c)).toList();

    final queryTokens = itemNameTokens(queryText);
    final lexical = <JournalMemoryData>[];
    if (queryTokens.isNotEmpty) {
      for (final card in coldCards) {
        if (lexical.length >= JournalPhysics.kColdRetrievalLimit) break;
        if (JournalPhysics.itemCardMentioned(card, queryTokens) ||
            JournalPhysics.episodeCardMentioned(card, queryTokens) ||
            JournalPhysics.birthdayCardMentioned(card, queryTokens)) {
          lexical.add(card);
        }
      }
      for (final card in lexical) {
        if (JournalPhysics.isBirthdayCard(card)) continue;
        await store.rewarmCard(card, storyDay: getCurrentStoryDay());
      }
      if (lexical.isNotEmpty) {
        debugPrint(
          '[Journal] 🔑 Resurfaced ${lexical.length} item card(s) by name',
        );
      }
    }

    final resurfaced = await _retrieveColdCards(
      coldCards.where((c) => !lexical.contains(c)).toList(),
      queryVector,
      currentEmotion,
    );

    final injected = [...pinned, ...hot, ...lexical, ...resurfaced];
    final lines = <String>[];
    final injectedContents = <String>[];
    var usedChars = 0;
    const budgetChars = kHotSetTokenBudget * 4;
    for (final card in injected) {
      final line =
          '- (${_label(card, userName)}${_when(card)}) ${card.content}';
      if (usedChars + line.length > budgetChars && lines.isNotEmpty) break;
      usedChars += line.length;
      lines.add(line);
      injectedContents.add(card.content);
    }
    if (lines.isEmpty) return empty;

    final (excerpt, expandedPositions) = isReachingForQuote(lastWords)
        ? _expandBestCard(injected, queryVector, messageCount)
        : ('', <int>{});

    final impulse = speechImpulse(
      injected: injected,
      lastWords: lastWords,
      seed: Object.hash(lastWords, messageCount),
    );
    final impulseBlock = impulse == null ? '' : '\n$impulse';
    final text =
        "\n[$characterName's private journal — personal memories from "
        'this chat, in their own words. Not new messages, and nothing here '
        'needs a reply. These shape how they feel and behave, and where '
        'anything else covers the same ground — the story recap, the lines '
        'above, or any other note about where $characterName stands with '
        '$userName — the feelings here are the truer guide:\n'
        '${lines.join('\n')}'
        '$excerpt'
        '$impulseBlock\n]\n';
    return (
      text: text,
      expandedPositions: expandedPositions,
      injectedContents: injectedContents,
    );
  }

  (String, Set<int>) _expandBestCard(
    List<JournalMemoryData> injected,
    List<double>? queryVector,
    int messageCount,
  ) {
    const none = ('', <int>{});
    final lookup = getMessageAt;
    if (queryVector == null || lookup == null || messageCount <= 0) {
      return none;
    }

    JournalMemoryData? best;
    var bestScore = JournalPhysics.kMinExpandSimilarity;
    for (final card in injected) {
      if (card.embedding == null || card.sourceMessageIds == null) continue;
      final vector = MemoryService.bytesToVector(
        card.embedding!,
        card.dimensions,
      );
      if (vector == null) continue;
      final similarity = MemoryService.cosineSimilarity(queryVector, vector);
      if (similarity >= bestScore) {
        bestScore = similarity;
        best = card;
      }
    }
    if (best == null) return none;

    List<int> positions;
    try {
      positions = (jsonDecode(best.sourceMessageIds!) as List)
          .whereType<num>()
          .map((n) => n.toInt())
          .toList();
    } catch (_) {
      return none;
    }
    positions = positions
        .where((p) => p < messageCount - JournalPhysics.kExpandMinAgeMessages)
        .toList();
    if (positions.isEmpty) return none;

    final quoted = <String>[];
    final used = <int>{};
    var chars = 0;
    for (final p in positions) {
      final msg = lookup(p);
      if (msg == null) continue;
      var text = msg.displayText.trim();
      if (text.isEmpty) continue;
      if (text.length > JournalPhysics.kExpandPerMessageChars) {
        text = '${text.substring(0, JournalPhysics.kExpandPerMessageChars)}…';
      }
      final line = '  «${msg.sender}: $text»';
      if (chars + line.length > JournalPhysics.kExpandTotalChars &&
          quoted.isNotEmpty) {
        break;
      }
      chars += line.length;
      quoted.add(line);
      used.add(p);
    }
    if (quoted.isEmpty) return none;
    debugPrint(
      '[Journal] 🔍 Expanded "${best.content.substring(0, best.content.length.clamp(0, 40))}…" '
      '(${used.length} verbatim line(s), similarity ${bestScore.toStringAsFixed(2)})',
    );
    return (
      '\nOne memory stands out sharply right now — they recall the exact '
          'words from that moment:\n${quoted.join('\n')}',
      used,
    );
  }

  Future<List<JournalMemoryData>> _retrieveColdCards(
    List<JournalMemoryData> cold,
    List<double>? query,
    String currentEmotion,
  ) async {
    if (cold.isEmpty || query == null) return const [];
    final withVectors = cold.where((c) => c.embedding != null).toList();
    if (withVectors.isEmpty) return const [];

    final scored = <(JournalMemoryData, double)>[];
    for (final card in withVectors) {
      final vector = MemoryService.bytesToVector(
        card.embedding!,
        card.dimensions,
      );
      if (vector == null) continue;
      final similarity = MemoryService.cosineSimilarity(query, vector);
      if (similarity < JournalPhysics.kMinColdSimilarity) continue;
      final congruent = JournalPhysics.moodCongruent(
        card.emotionLabel,
        currentEmotion,
      );
      scored.add((
        card,
        similarity + (congruent ? JournalPhysics.kMoodSimilarityBonus : 0.0),
      ));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));

    final picked = scored
        .take(JournalPhysics.kColdRetrievalLimit)
        .map((s) => s.$1)
        .toList();
    for (final card in picked) {
      await store.rewarmCard(card, storyDay: getCurrentStoryDay());
    }
    if (picked.isNotEmpty) {
      debugPrint(
        '[Journal] ♨ Resurfaced ${picked.length} cold card(s) '
        '(${scored.length} above similarity floor)',
      );
    }
    return picked;
  }

  String _label(JournalMemoryData card, String userName) {
    final category = switch (card.category) {
      'about_user' => 'about $userName',
      'about_us' => 'about us',
      'promise' => 'a promise',
      'item' => 'belongings',
      _ => 'a moment',
    };
    final emotion = card.emotionLabel;
    if (emotion == null || emotion.isEmpty) return category;
    if (card.originalEmotionLabel != null &&
        card.originalEmotionLabel != emotion) {
      return '$category, once felt ${card.originalEmotionLabel} — now feels '
          '$emotion';
    }
    final intensity = switch (card.emotionIntensity) {
      'strong' => ' (strongly)',
      'mild' => ' (mildly)',
      _ => '',
    };
    return '$category, felt $emotion$intensity';
  }

  String _when(JournalMemoryData card) {
    final (day, clock) = JournalStore.stampOf(card);
    if (day == null) return '';
    final label = storyDayLabel(day, getStoryStartDate(), clock: clock);
    return ' · $label — ${storyDaysAgo(getCurrentStoryDay() - day)}';
  }
}
