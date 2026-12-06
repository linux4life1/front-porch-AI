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

// T2 batch C, rows 10-12 — the three settings dialogs that are not the chat
// settings dialog: UiSettingsDialog (row 10, global defaults + a fantasy chat
// theme active), BackgroundSettingsDialog (row 11, "none" selected) and
// ModelSettingsDialog (row 12, the openRouter remote-backend branch).
// test/golden/COVERAGE.md. The pre-#788 versions of these surfaces are in git
// history as dialogs_more / dialogs_remaining bodies; this file runs on the
// REBUILT harness and keeps both orphaned baseline groups (`dialogs_more`,
// `dialogs_remaining`) so the regenerated PNGs overwrite them in place.
//
// DEVIATION, ROW 10 BODY 2: the old test seeded the fantasy theme through
// `chat.sessionThemeOverrides = ...`, but FakeChatService's setter is a
// deliberate no-op at HEAD (fakes.dart keeps the default-empty getter). The
// theme is therefore injected through UiSettingsDialog's own constructor
// (`themeOverrides` + `onThemeOverrides`) — the same owned-overrides path the
// chat page uses — so no shared fake had to grow stateful theme storage.
//
// MODEL DIALOG: the openRouter branch renders _remoteSettings only; the local
// branch's ModelManager / HardwareService / KoboldService providers are never
// read (old-test precedent). The dialog is now 540 wide, so the surface grew
// from the old 500x600 to 620x780 to fit it without overflow. settle:false —
// six TextEditingControllers (API URL / key / model / GPU layers / context).
//
// THEME MATRIX: rows 10-12 are not matrix rows in COVERAGE.md; the default
// Porch light+dark pair is the contract for them.
//
// Quality guard: every body carries its own direct matcher(s) proving the
// surface rendered — `expectThemedGoldens` lives in the harness file and the
// census cannot resolve it cross-file (test/quality/ rule Z).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/chat_theme_overrides.dart';
import 'package:front_porch_ai/services/chat_service.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/ui/dialogs/background_settings_dialog.dart';
import 'package:front_porch_ai/ui/dialogs/model_settings_dialog.dart';
import 'package:front_porch_ai/ui/dialogs/ui_settings_dialog.dart';

import '../support/creator_test_support.dart';
import '../support/fakes.dart';
import '../support/fakes_storage.dart';
import '../support/golden_app.dart';

void main() {
  // StorageService's constructor kicks off an async _init() that resolves
  // path_provider; without the mock that future rejects with a
  // MissingPluginException and fails the test even though no build-time read
  // ever touched the result.
  setupPathProviderMock();

  testWidgets('UiSettingsDialog — global defaults (no character)', (
    tester,
  ) async {
    final storage = FakeStorageService();
    addTearDown(storage.dispose);
    final chat = FakeChatService();
    addTearDown(chat.dispose);

    await expectThemedGoldens(
      tester,
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider<StorageService>.value(value: storage),
          ChangeNotifierProvider<ChatService>.value(value: chat),
        ],
        child: const UiSettingsDialog(),
      ),
      group: 'dialogs_more',
      name: 'ui_settings',
      surface: const Size(580, 1200),
    );
    expect(find.byType(UiSettingsDialog), findsOneWidget);
    expect(find.text('UI Settings'), findsOneWidget);
    expect(find.text('Chat Theme'), findsOneWidget);
    expect(find.text('Bubble Opacity'), findsOneWidget);
    // No theme active: the per-theme Font/Border rows are absent.
    expect(find.text('Font'), findsNothing);
  });

  testWidgets('UiSettingsDialog — fantasy chat theme active', (tester) async {
    final storage = FakeStorageService();
    addTearDown(storage.dispose);
    final chat = FakeChatService();
    addTearDown(chat.dispose);

    await expectThemedGoldens(
      tester,
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider<StorageService>.value(value: storage),
          ChangeNotifierProvider<ChatService>.value(value: chat),
        ],
        // Injected through the widget's own owned-overrides constructor
        // (see the file header: FakeChatService's setter is a no-op).
        child: UiSettingsDialog(
          themeOverrides: ChatThemeOverrides(themeId: 'fantasy'),
          onThemeOverrides: (_) {},
        ),
      ),
      group: 'dialogs_more',
      name: 'ui_settings_theme',
      surface: const Size(580, 1200),
    );
    expect(find.byType(UiSettingsDialog), findsOneWidget);
    // A theme is active: the Font dropdown row renders.
    expect(find.text('Font'), findsOneWidget);
    expect(find.text('Border'), findsNWidgets(2));
    expect(find.text('Bubble Opacity'), findsOneWidget);
  });

  testWidgets('BackgroundSettingsDialog — no background selected', (
    tester,
  ) async {
    final storage = FakeStorageService();
    addTearDown(storage.dispose);

    await expectThemedGoldens(
      tester,
      child: ChangeNotifierProvider<StorageService>.value(
        value: storage,
        child: const BackgroundSettingsDialog(),
      ),
      group: 'dialogs_more',
      name: 'background_settings',
      surface: const Size(600, 680),
    );
    expect(find.byType(BackgroundSettingsDialog), findsOneWidget);
    expect(find.text('Chat Background'), findsOneWidget);
    expect(find.text('Add Custom Background'), findsOneWidget);
    // The "None" tile is the selected default (chatBackground == 'none').
    expect(find.text('None'), findsOneWidget);
  });

  testWidgets(
    'ModelSettingsDialog — openRouter backend (remote settings only)',
    (tester) async {
      final llm = FakeLLMProvider(activeBackend: BackendType.openRouter);
      addTearDown(llm.dispose);
      final storage = FakeStorageService();
      addTearDown(storage.dispose);

      await expectThemedGoldens(
        tester,
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<LLMProvider>.value(value: llm),
            ChangeNotifierProvider<StorageService>.value(value: storage),
          ],
          child: const ModelSettingsDialog(),
        ),
        group: 'dialogs_remaining',
        name: 'model_settings',
        surface: const Size(620, 780),
        // TextEditingControllers for API key / URL / model name fields.
        settle: false,
      );
      expect(find.byType(ModelSettingsDialog), findsOneWidget);
      expect(find.text('Model Settings'), findsOneWidget);
      // The worker section's header renders below the remote settings.
      expect(find.text('Realism evals'), findsOneWidget);
    },
  );
}
