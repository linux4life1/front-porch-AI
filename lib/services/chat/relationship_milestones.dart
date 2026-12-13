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

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/chat/journal_store.dart';

class TierCrossing {
  final String axis;
  final int oldTier;
  final int newTier;
  final String oldLabel;
  final String newLabel;

  const TierCrossing({required this.axis, required this.oldTier, required this.newTier, required this.oldLabel, required this.newLabel});

  bool get rose => newTier > oldTier;
}

class RelationshipMilestones {
  RelationshipMilestones._();

  static String textFor(TierCrossing c) {
    final rose = c.rose;
    if (c.axis == 'long_term_trust') {
      return rose
          ? 'Long-term trust rose to ${c.newLabel} (was ${c.oldLabel}).'
          : 'Long-term trust fell to ${c.newLabel} (was ${c.oldLabel}).';
    }
    if (c.axis == 'trust') {
      if (c.oldLabel == c.newLabel) {
        return rose ? 'Trust edged upward (${c.newLabel}).' : 'Trust edged downward (${c.newLabel}).';
      }
      return rose ? 'Trust rose to ${c.newLabel} (was ${c.oldLabel}).' : 'Trust fell to ${c.newLabel} (was ${c.oldLabel}).';
    }
    if (c.axis == 'long_term') {
      if (c.oldLabel == c.newLabel) {
        return rose ? 'The long bond edged deeper (${c.newLabel}).' : 'The long bond edged thinner (${c.newLabel}).';
      }
      return rose
          ? 'Something deeper settled — the long bond feels ${c.newLabel} '
                '(was ${c.oldLabel}).'
          : 'Something deeper cracked — the long bond feels ${c.newLabel} '
                '(was ${c.oldLabel}).';
    }
    if (c.oldLabel == c.newLabel) {
      return rose ? 'Bond edged upward (${c.newLabel}).' : 'Bond edged downward (${c.newLabel}).';
    }
    return rose ? 'Bond deepened to ${c.newLabel} (was ${c.oldLabel}).' : 'Bond cooled to ${c.newLabel} (was ${c.oldLabel}).';
  }

  static String emotionFor(TierCrossing c) {
    if (c.axis == 'trust' || c.axis == 'long_term_trust') {
      return c.rose ? 'relieved' : 'wary';
    }
    if (c.axis == 'long_term') {
      return c.rose ? 'devoted' : 'wistful';
    }
    return c.rose ? 'warm' : 'hurt';
  }

  static Future<void> plant({
    required JournalStore store,
    required String sessionId,
    required String characterId,
    required TierCrossing crossing,
    List<int> sourcePositions = const [],
    int? storyDay,
    String? storyClock,
    required int maxCards,
  }) async {
    try {
      await store.addCard(
        sessionId: sessionId,
        characterId: characterId,
        content: textFor(crossing),
        category: 'moment',
        kind: 'milestone',
        emotionLabel: emotionFor(crossing),
        emotionIntensity: 'moderate',
        sourcePositions: sourcePositions,
        storyDay: storyDay,
        storyClock: storyClock,
        maxCards: maxCards,
      );
    } catch (e) {
      debugPrint('[Realism:Milestone] plant failed: $e');
    }
  }
}
