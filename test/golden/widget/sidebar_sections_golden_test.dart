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

// T2 batch A, row 2 — the chat sidebar's story-tool sections, one golden per
// section (test/golden/COVERAGE.md). The pre-#788 version of this file is in
// git history; this one runs on the REBUILT harness (real production theme,
// committed Inter TTFs, fixed surface). The Porch accordion chrome itself and
// the Character State panel (which owns the realism/needs/nsfw strips) are
// covered by the pilot suite (group_sidebar_parity_golden_test.dart), so this
// file covers the sections that sit beside them: scene-time, author's note,
// summary, chaos, lorebook, objectives.
//
// Every service is the shared timer-free FakeChatService; the story clock is
// seeded to the canonical fixed anchor (2026-06-30) inside the fake, so no
// golden here ever reads the wall clock. Panels that own a text field use
// settle: false (the blinking-cursor ticker would hang pumpAndSettle).
//
// Quality guard: every body carries its own direct matcher(s) proving the
// surface rendered — `expectThemedGoldens` lives in the harness file and the
// census cannot resolve it cross-file (test/quality/ rule Z).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/models/lorebook.dart';
import 'package:front_porch_ai/services/chat_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/ui/chat_components/sidebar/character_state/time_strip.dart';
import 'package:front_porch_ai/ui/chat_components/sidebar/journal_memory/summary_section.dart';
import 'package:front_porch_ai/ui/chat_components/sidebar/story_tools/author_note_section.dart';
import 'package:front_porch_ai/ui/chat_components/sidebar/story_tools/chaos_panel.dart';
import 'package:front_porch_ai/ui/chat_components/sidebar/story_tools/lorebook_panel.dart';
import 'package:front_porch_ai/ui/chat_components/sidebar/story_tools/objective_panel.dart';

import '../support/creator_test_support.dart';
import '../support/fakes.dart';
import '../support/golden_app.dart';

/// A sync StorageService (defaults only) for panels that read a setting at
/// build. Its async init is irrelevant to a static golden, and the settings
/// the sections read (passage-of-time default, weather unit) have field
/// defaults, so no golden here depends on initialized prefs.
StorageService _storage() {
  SharedPreferences.setMockInitialValues({});
  return StorageService();
}

void main() {
  setupPathProviderMock();

  testWidgets('TimeStrip — evening, day 3', (tester) async {
    final chat = FakeChatService(timeOfDay: 'evening', dayCount: 3);
    addTearDown(chat.dispose);
    final storage = _storage();
    addTearDown(storage.dispose);
    await expectThemedGoldens(
      tester,
      child: ChangeNotifierProvider<StorageService>.value(
        value: storage,
        child: SizedBox(width: 300, child: TimeStrip(chat: chat)),
      ),
      group: 'sidebar',
      name: 'time_strip_evening',
      surface: const Size(340, 120),
    );
    // Direct matchers (quality-guard rule Z): the strip rendered the seeded
    // story clock, not an error box.
    expect(find.byType(TimeStrip), findsOneWidget);
    expect(find.text('Evening'), findsOneWidget);
    expect(find.textContaining('Day 3'), findsOneWidget);
  });

  testWidgets('TimeStrip — dawn, day 1', (tester) async {
    final chat = FakeChatService(timeOfDay: 'dawn', dayCount: 1);
    addTearDown(chat.dispose);
    final storage = _storage();
    addTearDown(storage.dispose);
    await expectThemedGoldens(
      tester,
      child: ChangeNotifierProvider<StorageService>.value(
        value: storage,
        child: SizedBox(width: 300, child: TimeStrip(chat: chat)),
      ),
      group: 'sidebar',
      name: 'time_strip_dawn',
      surface: const Size(340, 120),
    );
    expect(find.byType(TimeStrip), findsOneWidget);
    expect(find.text('Dawn'), findsOneWidget);
    expect(find.textContaining('Day 1'), findsOneWidget);
  });

  testWidgets('AuthorNoteSection — populated note', (tester) async {
    final chat = FakeChatService(
      authorNote: '[Keep the tone wry. {{char}} avoids direct answers.]',
      authorNoteStrength: 4,
    );
    addTearDown(chat.dispose);
    await expectThemedGoldens(
      tester,
      child: SizedBox(width: 320, child: AuthorNoteSection(chatService: chat)),
      group: 'sidebar',
      name: 'author_note',
      surface: const Size(360, 360),
      // Owns a text field (blinking-cursor ticker).
      settle: false,
    );
    expect(find.byType(AuthorNoteSection), findsOneWidget);
    expect(find.text("Author's Note"), findsOneWidget);
    expect(find.textContaining('wry'), findsOneWidget);
  });

  testWidgets('AuthorNoteSection — switched off, kept and greyed', (
    tester,
  ) async {
    final chat = FakeChatService(
      authorNote: '[Keep the tone wry. {{char}} avoids direct answers.]',
      authorNoteStrength: 4,
      authorNoteEnabled: false,
    );
    addTearDown(chat.dispose);
    await expectThemedGoldens(
      tester,
      child: SizedBox(width: 320, child: AuthorNoteSection(chatService: chat)),
      group: 'sidebar',
      name: 'author_note_off',
      surface: const Size(360, 360),
      // Owns a text field (blinking-cursor ticker).
      settle: false,
    );
    expect(find.byType(AuthorNoteSection), findsOneWidget);
    expect(find.text("Author's Note"), findsOneWidget);
    // The note survives the switch-off: the body is still mounted, greyed.
    expect(find.textContaining('wry'), findsOneWidget);
  });

  testWidgets('SummarySection — populated recap', (tester) async {
    final chat = FakeChatService(
      summary:
          '{{user}} and {{char}} agreed to meet at the harbor at dawn '
          'after {{char}} admitted the lighthouse logs were forged.',
      summaryLastIndex: 12,
    );
    addTearDown(chat.dispose);
    final storage = _storage();
    addTearDown(storage.dispose);
    await expectThemedGoldens(
      tester,
      child: ChangeNotifierProvider<StorageService>.value(
        value: storage,
        child: SizedBox(width: 320, child: SummarySection(chatService: chat)),
      ),
      group: 'sidebar',
      name: 'summary',
      surface: const Size(360, 420),
      // Owns a text field (blinking-cursor ticker).
      settle: false,
    );
    expect(find.byType(SummarySection), findsOneWidget);
    expect(find.text('Where we are'), findsOneWidget);
    expect(find.textContaining('harbor'), findsOneWidget);
  });

  testWidgets('ChaosPanel — enabled with pressure', (tester) async {
    final chat = FakeChatService();
    addTearDown(chat.dispose);
    // Stateless panel — seed the service before rendering to show the
    // enabled state (pressure gauge + spin control).
    chat.chaosModeService.loadScalars(modeEnabled: true, pressure: 60);
    await expectThemedGoldens(
      tester,
      child: SizedBox(
        width: 320,
        child: ChaosPanel(chat: chat, onSpinRequested: () {}),
      ),
      group: 'sidebar',
      name: 'chaos',
      surface: const Size(360, 360),
    );
    expect(find.byType(ChaosPanel), findsOneWidget);
    expect(find.text('Chaos Mode'), findsOneWidget);
  });

  testWidgets('LorebookSection — character with entries', (tester) async {
    final character = CharacterCard(
      name: 'Aria Vale',
      lorebook: Lorebook(
        entries: [
          LorebookEntry(
            key: 'lighthouse',
            content: 'The lamp at the cape never goes dark.',
          ),
          LorebookEntry(
            key: 'storm',
            content: 'A wreck washed in last winter; salvage debts linger.',
          ),
        ],
      ),
    );
    await expectThemedGoldens(
      tester,
      child: SizedBox(
        width: 340,
        child: LorebookSection(character: character, activeLore: const {}),
      ),
      group: 'sidebar',
      name: 'lorebook',
      surface: const Size(380, 420),
      settle: false,
    );
    expect(find.byType(LorebookSection), findsOneWidget);
    expect(find.text('Lorebook'), findsOneWidget);
    // Entry chips render the entry displayName (the key when no name).
    expect(find.text('lighthouse'), findsOneWidget);
    expect(find.text('storm'), findsOneWidget);
  });

  testWidgets('ObjectivePanel — no active objective', (tester) async {
    final chat = FakeChatService();
    addTearDown(chat.dispose);
    await expectThemedGoldens(
      tester,
      // The panel nests a Consumer<ChatService>, so provide it in the tree.
      child: ChangeNotifierProvider<ChatService>.value(
        value: chat,
        child: SizedBox(width: 320, child: ObjectivePanel(chatService: chat)),
      ),
      group: 'sidebar',
      name: 'objective_empty',
      surface: const Size(360, 360),
      // Owns a text field (blinking-cursor ticker).
      settle: false,
    );
    expect(find.byType(ObjectivePanel), findsOneWidget);
    expect(find.text('Objectives'), findsOneWidget);
  });
}
