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
import 'dart:math';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/pockets.dart';
import 'package:front_porch_ai/utils/utils.dart';

class JournalPhysics {
  JournalPhysics._(); // static namespace, never instantiated

  static const double kMaxHeat = 1.0;

  static const double kBaseDecayPerPass = 0.15;

  static const double kModerateDecayFactor = 0.5;
  static const double kStrongDecayFactor = 0.15;

  static const double kColdThreshold = 0.35;

  static const double kRewarmHeat = 0.75;

  static const double kMoodBoost = 0.25;

  static const double kMoodSimilarityBonus = 0.1;

  static const double kMinColdSimilarity = 0.35;

  static const int kColdRetrievalLimit = 3;

  static const double kMinExpandSimilarity = 0.45;

  static const int kExpandPerMessageChars = 400;
  static const int kExpandTotalChars = 1000;

  static const int kExpandMinAgeMessages = 30;

  static const int kEventBondSwing = 12;
  static const int kEventTrustSwing = 12;

  static const int kFirstPassCap = 50;

  static String? cardKind(JournalMemoryData card) {
    final raw = card.metadata;
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? decoded['kind'] as String? : null;
    } catch (_) {
      return null;
    }
  }

  static bool isMilestone(JournalMemoryData card) => cardKind(card) == 'milestone';

  static bool isPromise(JournalMemoryData card) => cardKind(card) == 'promise';

  static bool isLedgerCard(JournalMemoryData card) => isMilestone(card) || isPromise(card);

  static bool isBirthdayCard(JournalMemoryData card) => cardKind(card) == 'birthday';

  static bool isPassLockedCard(JournalMemoryData card) =>
      isBirthdayCard(card) || isItemCard(card) || isLedgerCard(card);

  static String? birthdayOwnerOf(JournalMemoryData card) {
    final raw = card.metadata;
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? decoded['owner'] as String? : null;
    } catch (_) {
      return null;
    }
  }

  static bool isItemCard(JournalMemoryData card) => cardKind(card) == 'item';

  static bool isEpisodeCard(JournalMemoryData card) => cardKind(card) == 'episode';

  static String? episodeKindOf(JournalMemoryData card) {
    final raw = card.metadata;
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? decoded['episode'] as String? : null;
    } catch (_) {
      return null;
    }
  }

  static String? episodeOccupationOf(JournalMemoryData card) {
    final raw = card.metadata;
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? decoded['occupation'] as String? : null;
    } catch (_) {
      return null;
    }
  }

  static bool episodeCardMentioned(JournalMemoryData card, Set<String> queryTokens) {
    if (queryTokens.isEmpty || !isEpisodeCard(card)) return false;
    if (episodeKindOf(card) == 'work' &&
        (queryTokens.contains('work') || queryTokens.contains('job') || queryTokens.contains('shift'))) {
      return true;
    }
    final occ = episodeOccupationOf(card);
    if (occ != null && itemNameTokens(occ).any(queryTokens.contains)) {
      return true;
    }
    return itemNameTokens(card.content).any(queryTokens.contains);
  }

  static String? itemOf(JournalMemoryData card) {
    final raw = card.metadata;
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? decoded['item'] as String? : null;
    } catch (_) {
      return null;
    }
  }

  static const Set<String> _birthdayCueTokens = {'birthday', 'bday', 'born', 'turning', 'cake'};

  static bool birthdayCardMentioned(JournalMemoryData card, Set<String> queryTokens) {
    if (queryTokens.isEmpty || !isBirthdayCard(card)) return false;
    return queryTokens.any(_birthdayCueTokens.contains);
  }

  static bool itemCardMentioned(JournalMemoryData card, Set<String> queryTokens) {
    if (queryTokens.isEmpty || !isItemCard(card)) return false;
    final name = itemOf(card);
    if (name == null || name.isEmpty) return false;
    return itemNameTokens(name).any(queryTokens.contains);
  }

  static double cooledHeat(JournalMemoryData card) {
    if (card.pinned || isLedgerCard(card) || isBirthdayCard(card)) {
      return card.heat;
    }
    final factor = switch (card.emotionIntensity) {
      'strong' => kStrongDecayFactor,
      'moderate' => kModerateDecayFactor,
      _ => 1.0,
    };
    return max(0.0, card.heat - kBaseDecayPerPass * factor);
  }

  static bool isHot(JournalMemoryData card) {
    if (isLedgerCard(card)) return false;
    return card.pinned || card.heat >= kColdThreshold;
  }

  static String emotionFamily(String? label) {
    final l = (label ?? '').trim().toLowerCase().replaceAll(' ', '_');
    if (l.isEmpty) return '';
    return EmotionLabels.nuancedToStandard[l] ?? l;
  }

  static bool moodCongruent(String? cardEmotion, String currentEmotion) {
    final current = emotionFamily(currentEmotion);
    if (current.isEmpty) return false;
    final card = emotionFamily(cardEmotion);
    return card.isNotEmpty && card == current;
  }

  static double hotSortKey(JournalMemoryData card, String currentEmotion) =>
      card.heat + (moodCongruent(card.emotionLabel, currentEmotion) ? kMoodBoost : 0.0);

  static bool metadataIsSalient(Map<String, dynamic>? meta) {
    if (meta == null) return false;
    final bond = meta['bond_delta'];
    if (bond is int && bond.abs() >= kEventBondSwing) return true;
    final trust = meta['trust_delta'];
    if (trust is int && trust.abs() >= kEventTrustSwing) return true;
    final repair = meta['trust_repair_verdict'];
    if (repair is String && repair.isNotEmpty) return true;
    final chance = meta['chance_time_event'];
    if (chance is String && chance.isNotEmpty) return true;
    return false;
  }

  static bool hasSalientEvent(List<ChatMessage> window) {
    for (final m in window) {
      if (metadataIsSalient(m.activeMetadata)) return true;
    }
    return false;
  }

  static String? topHotJournalLine(List<JournalMemoryData> cards, String currentEmotion) {
    JournalMemoryData? best;
    var bestKey = double.negativeInfinity;
    for (final c in cards) {
      if (!isHot(c)) continue;
      final key = hotSortKey(c, currentEmotion);
      if (best == null || key > bestKey || (key == bestKey && c.createdAt.isAfter(best.createdAt))) {
        best = c;
        bestKey = key;
      }
    }
    final text = best?.content.trim() ?? '';
    return text.isEmpty ? null : text;
  }
}
