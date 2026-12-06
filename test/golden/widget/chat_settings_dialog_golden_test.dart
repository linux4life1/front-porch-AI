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

// T2 batch C, row 9 — ChatSettingsDialog, the per-chat settings dialog:
// system-prompt source chips, the thinking block, the generation section,
// stop sequences, the banned-phrases editor (local backend only) and the
// output sanitizer. test/golden/COVERAGE.md. The pre-#788 version of this
// surface is in git history as one body of dialogs_more_golden_test.dart;
// this file runs on the REBUILT harness and keeps the orphaned `dialogs_more`
// baseline group so the regenerated PNGs overwrite it in place.
//
// WHY THIS SURFACE GETS THE FULL THEME MATRIX: COVERAGE.md row 9 is the
// approved non-Porch row of the dialog tier. The dialog paints entirely
// through AppColors.* helpers, so Midnight and High Contrast prove the
// palette plumbing in pixels, not just in code review.
//
// TWO BODIES, ONE BRANCH SPLIT: the local backend (FakeLLMProvider's default
// kobold) keeps the Banned Phrases editor; the openRouter branch hides it
// (`if (!isRemote)`) and re-ranges the context-size slider. Both bodies pin
// that split, so a refactor cannot silently drop one branch's controls.
//
// WHY THE REMOTE BODY SCROLLS: the first CI dispatch proved the two branches
// are BYTE-IDENTICAL at the default 800px fold — every divergence (the hidden
// editor, the re-ranged slider) lives below it, so an unscrolled remote
// capture would be a duplicate golden pinning nothing. The remote body
// therefore jumps its scroller to maxScrollExtent in `afterPump`, capturing
// the divergent tail: the Stop Sequences / Output Sanitizer region where the
// local branch would show the Banned Phrases editor.
//
// STORAGE: FakeStorageService over real *Settings objects (batch A/B
// precedent). `genPresetsOf` catches the fake's NoSuchMethodError for the
// un-overridden genPreset getters and renders the preset row as an empty box
// — the established fake contract, not a silent gap.
//
// settle:false — didChangeDependencies creates the banned-phrases
// TextEditingController; the old test's precedent is that the cursor ticker
// blocks pumpAndSettle.
//
// Quality guard: every body carries its own direct matcher(s) proving the
// surface rendered — `expectThemedGoldens` lives in the harness file and the
// census cannot resolve it cross-file (test/quality/ rule Z).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/services/chat_service.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/ui/dialogs/chat_settings_dialog.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

import '../support/creator_test_support.dart';
import '../support/fakes.dart';
import '../support/fakes_storage.dart';
import '../support/golden_app.dart';

const _group = 'dialogs_more';

/// The theme matrix for row 9: the default Porch light+dark pair plus
/// Midnight dark and High Contrast light+dark (COVERAGE.md).
const _themeMatrix = <GoldenTheme>[
  (theme: AppThemeId.porch, brightness: Brightness.light),
  (theme: AppThemeId.porch, brightness: Brightness.dark),
  (theme: AppThemeId.midnight, brightness: Brightness.dark),
  (theme: AppThemeId.highContrast, brightness: Brightness.light),
  (theme: AppThemeId.highContrast, brightness: Brightness.dark),
];

void main() {
  // StorageService's constructor kicks off an async _init() that resolves
  // path_provider; without the mock that future rejects with a
  // MissingPluginException and fails the test even though no build-time read
  // ever touched the result.
  setupPathProviderMock();

  testWidgets('ChatSettingsDialog — local backend, default gen settings', (
    tester,
  ) async {
    final storage = FakeStorageService();
    addTearDown(storage.dispose);
    final llm = FakeLLMProvider();
    addTearDown(llm.dispose);
    final chat = FakeChatService();
    addTearDown(chat.dispose);

    await expectThemedGoldens(
      tester,
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider<StorageService>.value(value: storage),
          ChangeNotifierProvider<LLMProvider>.value(value: llm),
          ChangeNotifierProvider<ChatService>.value(value: chat),
        ],
        child: const ChatSettingsDialog(),
      ),
      group: _group,
      name: 'chat_settings',
      surface: const Size(580, 800),
      // didChangeDependencies creates TextEditingControllers for the
      // stop-sequences and banned-phrases fields — cursor tickers block
      // pumpAndSettle (old-test precedent).
      settle: false,
      themes: _themeMatrix,
    );
    expect(find.byType(ChatSettingsDialog), findsOneWidget);
    expect(find.text('Chat Settings'), findsOneWidget);
    expect(find.text('System prompt'), findsOneWidget);
    // The local branch keeps the banned-phrases editor.
    expect(find.text('Banned Phrases'), findsOneWidget);
  });

  testWidgets('ChatSettingsDialog — remote backend (openRouter)', (
    tester,
  ) async {
    final storage = FakeStorageService();
    addTearDown(storage.dispose);
    final llm = FakeLLMProvider(activeBackend: BackendType.openRouter);
    addTearDown(llm.dispose);
    final chat = FakeChatService();
    addTearDown(chat.dispose);

    await expectThemedGoldens(
      tester,
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider<StorageService>.value(value: storage),
          ChangeNotifierProvider<LLMProvider>.value(value: llm),
          ChangeNotifierProvider<ChatService>.value(value: chat),
        ],
        child: const ChatSettingsDialog(),
      ),
      group: _group,
      name: 'chat_settings_remote',
      surface: const Size(580, 800),
      settle: false,
      themes: _themeMatrix,
      // The branch divergence is below the 800px fold (file header): jump the
      // dialog's body scroller to the end of its content so the captured tail
      // actually shows the remote branch — Stop Sequences straight into Output
      // Sanitizer, with no Banned Phrases editor in between. jumpTo is
      // instantaneous, so the extra 50ms pump stays deterministic.
      afterPump: (tester) async {
        final scroller = tester.state<ScrollableState>(
          find.byType(Scrollable).first,
        );
        scroller.position.jumpTo(scroller.position.maxScrollExtent);
      },
    );
    expect(find.byType(ChatSettingsDialog), findsOneWidget);
    expect(find.text('Chat Settings'), findsOneWidget);
    // The remote branch hides the local-only banned-phrases editor.
    expect(find.text('Banned Phrases'), findsNothing);
    // The output sanitizer is backend-independent and stays.
    expect(find.text('Output Sanitizer'), findsOneWidget);
  });
}
