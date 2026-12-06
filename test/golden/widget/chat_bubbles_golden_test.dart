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

// T2 batch A, row 5 — chat bubble surfaces. MessageBubble is the
// highest-value chat component: it embeds the realism chip row, TTS controls
// and the greeting swipe row. These goldens freeze the bubble layout in the
// full theme matrix CLAUDE.md mandates for this surface — Porch light + dark,
// PLUS Midnight dark and High Contrast light + dark — for the user side, the
// plain AI side, and the AI side with realism chips, so a regression that
// silently drops chips fails loudly here. The pre-#788 version of this file is
// in git history; this one runs on the REBUILT harness.
//
// Provider tree required by MessageBubble:
//   StorageService     (bubbleOpacity, textScale, colors)
//   TtsService         (isSpeaking/isGenerating/currentMessageId/…)
//   ChatService        (isGroupMode, messages, isGenerating, suggestedActions, …)
//   UserPersonaService (personas — empty list → no-op persona row)
//
// Two drift notes from the pre-#788 version, both load-bearing:
//   1. `needs_deltas` is now a map of per-need maps ({'social': {'delta': 12}}),
//      not a flat {need: int}. Seeding ints yields delta 0 and the chip is
//      skipped, so the realism golden would silently render no needs chips.
//   2. AI bubbles use index=1: GreetingSwipeRow (which reads
//      isSelectableGreeting/openingAllGreetings at build) mounts only at
//      index 0, and the reprocess pills early-return unless the message is
//      the last one — index 1 over a one-message list keeps both off the
//      fake's unwired paths.
//
// Quality guard: every body carries its own direct matcher(s) proving the
// surface rendered — `expectThemedGoldens` lives in the harness file and the
// census cannot resolve it cross-file (test/quality/ rule Z).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/models/chat_message.dart';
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

/// Sync StorageService — defaults only (bubbleOpacity 1.0, textScale 1.0).
/// The async init is irrelevant for a static golden.
StorageService _storage() {
  SharedPreferences.setMockInitialValues({});
  return StorageService();
}

/// Wrap a MessageBubble in the full provider tree it requires.
Widget _bubbleTree({
  required ChatMessage message,
  required FakeChatService chat,
  required FakeTtsService tts,
  required StorageService storage,
  CharacterCard? character,
  int index = 1,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<StorageService>.value(value: storage),
      ChangeNotifierProvider<TtsService>.value(value: tts),
      ChangeNotifierProvider<ChatService>.value(value: chat),
      ChangeNotifierProvider<UserPersonaService>.value(
        value: FakeUserPersonaService(),
      ),
    ],
    child: SizedBox(
      width: 680,
      child: MessageBubble(
        message: message,
        index: index,
        character: character,
        chatService: chat,
      ),
    ),
  );
}

void main() {
  setupPathProviderMock();

  testWidgets('MessageBubble — user message', (tester) async {
    final msg = ChatMessage(
      text: 'What do you know about the lighthouse?',
      sender: 'User',
      isUser: true,
    );
    final chat = FakeChatService(messages: [msg]);
    addTearDown(chat.dispose);
    final tts = FakeTtsService();
    addTearDown(tts.dispose);
    final storage = _storage();
    addTearDown(storage.dispose);

    await expectThemedGoldens(
      tester,
      child: _bubbleTree(
        message: msg,
        chat: chat,
        tts: tts,
        storage: storage,
      ),
      group: 'chat',
      name: 'bubble_user',
      surface: const Size(720, 160),
      themes: _themeMatrix,
    );
    expect(find.byType(MessageBubble), findsOneWidget);
    expect(find.text('What do you know about the lighthouse?'), findsOneWidget);
    // The header renders the sender label on both sides.
    expect(find.text('User'), findsOneWidget);
  });

  testWidgets('MessageBubble — AI character message (plain)', (tester) async {
    final character = CharacterCard(name: 'Aria Vale');
    final msg = ChatMessage(
      text: '"The lamp at the cape never goes dark," she said quietly.',
      sender: 'Aria Vale',
      isUser: false,
    );
    final chat = FakeChatService(
      activeCharacter: character,
      messages: [msg],
    );
    addTearDown(chat.dispose);
    final tts = FakeTtsService();
    addTearDown(tts.dispose);
    final storage = _storage();
    addTearDown(storage.dispose);

    await expectThemedGoldens(
      tester,
      child: _bubbleTree(
        message: msg,
        chat: chat,
        tts: tts,
        storage: storage,
        character: character,
      ),
      group: 'chat',
      name: 'bubble_ai_plain',
      surface: const Size(720, 200),
      themes: _themeMatrix,
    );
    expect(find.byType(MessageBubble), findsOneWidget);
    expect(find.textContaining('lamp at the cape'), findsOneWidget);
    // Plain message: no realism chips rendered.
    expect(find.textContaining('Bond:'), findsNothing);
    expect(find.textContaining('Trust:'), findsNothing);
  });

  testWidgets('MessageBubble — AI message with realism chips', (tester) async {
    final character = CharacterCard(name: 'Aria Vale');
    final msg = ChatMessage(
      text:
          '"You came," she said, turning from the lamp. '
          '"I wasn\'t sure you would."',
      sender: 'Aria Vale',
      isUser: false,
      metadata: {
        'bond_delta': 15,
        'bond_reason': 'showed concern for her safety',
        'emotion_label': 'affection',
        'arousal_delta': 0,
        'trust_delta': 8,
        'trust_reason': 'kept their promise',
        // Drift fix vs the pre-#788 seeding: needs_deltas is a map of
        // per-need maps now; flat ints would render no chips at all.
        'needs_deltas': {
          'social': {'delta': 12, 'reason': 'talked for an hour'},
          'fun': {'delta': 6},
        },
      },
    );
    final chat = FakeChatService(
      activeCharacter: character,
      characterEmotion: 'affection',
      emotionIntensity: 'moderate',
      messages: [msg],
    );
    addTearDown(chat.dispose);
    final tts = FakeTtsService();
    addTearDown(tts.dispose);
    final storage = _storage();
    addTearDown(storage.dispose);

    await expectThemedGoldens(
      tester,
      child: _bubbleTree(
        message: msg,
        chat: chat,
        tts: tts,
        storage: storage,
        character: character,
      ),
      group: 'chat',
      name: 'bubble_ai_realism',
      surface: const Size(720, 380),
      themes: _themeMatrix,
    );
    expect(find.byType(MessageBubble), findsOneWidget);
    // The chip row really rendered: bond, trust, mood and needs chips.
    expect(find.text('Bond: +15'), findsOneWidget);
    expect(find.text('Trust: +8'), findsOneWidget);
    expect(find.text('Mood: affection'), findsOneWidget);
    expect(find.text('Social +12'), findsOneWidget);
    expect(find.text('Fun +6'), findsOneWidget);
  });
}