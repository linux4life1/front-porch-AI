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

@Tags(['golden'])
@TestOn('linux')
library;

// T2 batch A, row 5 — the chat transcript's MessageBubble in its three
// shapes: a user message, a plain AI message, and an AI message carrying
// realism chips (bond / mood / trust / needs deltas). The pre-#788 version
// of this file is in git history; this one runs on the REBUILT harness and
// carries the full theme matrix CLAUDE.md mandates for this surface: Porch
// light + dark, PLUS Midnight dark and High Contrast light + dark.
//
// Two traps this file documents for the next person:
//
//   1. index MUST be 1, never 0. message_bubble.dart mounts a
//      GreetingSwipeRow at `index == 0 && !message.isUser`, and that row
//      reads isSelectableGreeting / openingAllGreetings at build — members
//      the shared FakeChatService does not override, so an index-0 AI body
//      throws mid-build (an unoverridden extension call from a fake reaches
//      ChatService privates). index 1 keeps the bubble out of the greeting
//      path entirely; _reprocessPills early-returns for it.
//
//   2. needs_deltas is a MAP OF MAPS, not ints. message_bubble.realism.dart
//      reads `(data is Map) ? (data['delta'] as int? ?? 0) : 0` — seeding
//      `{'social': 12}` yields delta 0 and the chip is silently skipped,
//      so the golden would pin a bubble WITHOUT the needs row and the test
//      would pass while proving nothing. Seed
//      `{'social': {'delta': 12, 'reason': ...}}`.
//
// The bubble reads StorageService (bubble opacity, user/AI bubble colours,
// border theme), ChatService (action row, persona filter), TtsService and
// UserPersonaService at build; the shared fakes answer every member the
// build path touches. Tap-only members (speak, edit, fork, delete) throw via
// noSuchMethod but never fire in a static golden. isGenerating is false, so
// no live-thinking timer mounts and pumpAndSettle is safe (settle default).
//
// Quality guard: every body carries its own direct matcher(s) proving the
// surface rendered — `expectThemedGoldens` lives in the harness file and the
// census cannot resolve it cross-file (test/quality/ rule Z).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/models/chat_message.dart';
import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/services/chat_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/tts_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';
import 'package:front_porch_ai/ui/chat_components/bubbles/message_bubble.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

import '../support/creator_test_support.dart';
import '../support/fakes.dart';
import '../support/golden_app.dart';

/// The theme matrix for this surface: the default Porch light+dark pair plus
/// Midnight dark and High Contrast light+dark (COVERAGE.md row 5).
const _themeMatrix = <GoldenTheme>[
  (theme: AppThemeId.porch, brightness: Brightness.light),
  (theme: AppThemeId.porch, brightness: Brightness.dark),
  (theme: AppThemeId.midnight, brightness: Brightness.dark),
  (theme: AppThemeId.highContrast, brightness: Brightness.light),
  (theme: AppThemeId.highContrast, brightness: Brightness.dark),
];

/// Sync StorageService (defaults only): the bubble reads bubble opacity,
/// user/AI bubble colours and the border theme from it at build; the async
/// init is irrelevant here and the field defaults are deterministic.
StorageService _storage() {
  SharedPreferences.setMockInitialValues({});
  return StorageService();
}

/// One [MessageBubble] in the provider set its build path reads:
/// StorageService (colours/opacity), TtsService (speak affordances),
/// ChatService (action row, persona filter) and UserPersonaService.
/// [index] is 1 in every body here — see the header's trap note.
Widget _bubbleTree({
  required ChatMessage message,
  CharacterCard? character,
  required FakeChatService chat,
}) {
  final storage = _storage();
  addTearDown(storage.dispose);
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<StorageService>.value(value: storage),
      ChangeNotifierProvider<TtsService>.value(value: FakeTtsService()),
      ChangeNotifierProvider<ChatService>.value(value: chat),
      ChangeNotifierProvider<UserPersonaService>.value(
        value: FakeUserPersonaService(),
      ),
    ],
    child: SizedBox(
      width: 680,
      child: MessageBubble(
        message: message,
        index: 1,
        character: character,
        chatService: chat,
      ),
    ),
  );
}

void main() {
  setupPathProviderMock();

  testWidgets('MessageBubble — user message', (tester) async {
    final message = ChatMessage(
      text: 'What do you know about the lighthouse?',
      sender: 'User',
      isUser: true,
    );
    final chat = FakeChatService(messages: [message]);
    addTearDown(chat.dispose);
    await expectThemedGoldens(
      tester,
      child: _bubbleTree(message: message, chat: chat),
      group: 'chat',
      name: 'bubble_user',
      surface: const Size(720, 160),
      themes: _themeMatrix,
    );
    expect(find.byType(MessageBubble), findsOneWidget);
    expect(find.text('What do you know about the lighthouse?'), findsOneWidget);
  });

  testWidgets('MessageBubble — AI plain, no metadata', (tester) async {
    final character = CharacterCard(name: 'Aria Vale');
    final message = ChatMessage(
      text: '"The lamp at the cape never goes dark," she said quietly.',
      sender: 'Aria Vale',
      isUser: false,
    );
    final chat = FakeChatService(activeCharacter: character, messages: [
      message,
    ]);
    addTearDown(chat.dispose);
    await expectThemedGoldens(
      tester,
      child: _bubbleTree(
        message: message,
        character: character,
        chat: chat,
      ),
      group: 'chat',
      name: 'bubble_ai_plain',
      surface: const Size(720, 200),
      themes: _themeMatrix,
    );
    expect(find.byType(MessageBubble), findsOneWidget);
    expect(find.textContaining('lamp at the cape'), findsWidgets);
  });

  testWidgets('MessageBubble — AI with realism chips (bond/mood/trust/needs)', (
    tester,
  ) async {
    final character = CharacterCard(name: 'Aria Vale');
    final message = ChatMessage(
      text: '"You kept your promise," she said softly.',
      sender: 'Aria Vale',
      isUser: false,
      // needs_deltas is a map of maps: {'social': {'delta': 12, ...}}.
      // An int seed would parse as delta 0 and silently skip the chip.
      metadata: {
        'bond_delta': 15,
        'bond_reason': 'showed concern for her safety',
        'emotion_label': 'affection',
        'arousal_delta': 0,
        'trust_delta': 8,
        'trust_reason': 'kept their promise',
        'needs_deltas': {
          'social': {'delta': 12, 'reason': 'talked for an hour'},
          'fun': {'delta': 6},
        },
      },
    );
    final chat = FakeChatService(
      activeCharacter: character,
      messages: [message],
      characterEmotion: 'affection',
      emotionIntensity: 'moderate',
    );
    addTearDown(chat.dispose);
    await expectThemedGoldens(
      tester,
      child: _bubbleTree(
        message: message,
        character: character,
        chat: chat,
      ),
      group: 'chat',
      name: 'bubble_ai_realism',
      surface: const Size(720, 380),
      themes: _themeMatrix,
    );
    expect(find.byType(MessageBubble), findsOneWidget);
    // The chip labels are built in message_bubble.realism.dart:
    // 'Bond: +$delta', 'Trust: +$delta', 'Mood: $label', '$Need +$delta'.
    expect(find.text('Bond: +15'), findsOneWidget);
    expect(find.text('Trust: +8'), findsOneWidget);
    expect(find.text('Mood: affection'), findsOneWidget);
    expect(find.text('Social +12'), findsOneWidget);
    expect(find.text('Fun +6'), findsOneWidget);
  });
}