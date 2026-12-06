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

// T2 batch B, row 8 — the three redesigned Settings tabs (General,
// Appearance, Generation), each at the wide desktop surface and the phone
// surface: the One UI rule checked in pixels. test/golden/COVERAGE.md. The
// pre-#788 version of this file is in git history as one looping body; this one
// runs on the REBUILT harness, splits the loop into one body per tab x size
// (the quality guard needs >=2 bodies per file and >=2 assertions per body),
// and keeps the orphaned `settings_tabs` baseline group so the regenerated PNGs
// overwrite it in place.
//
// WHY THE STRUCTURAL GUARDS WERE NOT ENOUGH: settings_parity_manifest_test and
// one_ui_parity_test check which controls exist and on which tab; they stayed
// green over a control whose painted element had been hidden by its own styling.
// These goldens pin how the tabs actually render, so the next redesign cannot
// drift silently.
//
// THEME MATRIX: General and Generation take the default Porch light+dark pair.
// Appearance additionally takes the five-theme matrix (Porch l+d, Midnight
// dark, High Contrast l+d) — COVERAGE.md row 8 is the approved matrix row, and
// the Appearance tab is where a non-Porch palette is actually painted.
//
// STORAGE: the tabs read StorageService heavily at build. A sync `StorageService()`
// over `SharedPreferences.setMockInitialValues({})` is enough: every *Settings
// object it exposes has field defaults, and its async init (never awaited here)
// only wires prefs and the notify callback, so a build-time read is safe and no
// `runAsync` is needed (batch A precedent).
//
// APPEARANCE'S MODE: [ThemeCardGrid] faithfully follows `AppearanceSettings`,
// whose mode defaults to DARK. The house harness pumps its own MaterialApp
// brightness and knows nothing about that model, so without [_ModeSyncedToHarness]
// the light passes would paint every theme card — including the selected one —
// in its dark palette: a cream page advertising a dark gallery. The production
// app can never diverge (its root derives the MaterialApp theme from this same
// model); the test tree must not fake a state the app cannot hold.
//
// Quality guard: every body carries its own direct matcher(s) proving the
// surface rendered — `expectThemedGoldens` lives in the harness file and the
// census cannot resolve it cross-file (test/quality/ rule Z).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/settings/tabs/appearance_tab/theme_card_grid.dart';
import 'package:front_porch_ai/ui/settings/tabs/tabs.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

import '../support/creator_test_support.dart';
import '../support/fakes.dart';
import '../support/golden_app.dart';

const _group = 'settings_tabs';

/// The theme matrix for the Appearance tab: the default Porch light+dark pair
/// plus Midnight dark and High Contrast light+dark (COVERAGE.md row 8).
const _themeMatrix = <GoldenTheme>[
  (theme: AppThemeId.porch, brightness: Brightness.light),
  (theme: AppThemeId.porch, brightness: Brightness.dark),
  (theme: AppThemeId.midnight, brightness: Brightness.dark),
  (theme: AppThemeId.highContrast, brightness: Brightness.light),
  (theme: AppThemeId.highContrast, brightness: Brightness.dark),
];

/// Forces [AppearanceSettings.mode] to follow the brightness the harness pumps
/// this pass with, so [ThemeCardGrid] paints the palettes the page is actually
/// on.
///
/// It does this in [build] rather than `didChangeDependencies` on purpose: the
/// harness re-pumps one widget tree per theme pass, so the State (and therefore
/// `didChangeDependencies`) may be reused across passes, while `build` runs
/// before every descendant's build in every pass. The write is idempotent and
/// safe during build because this [StorageService] was never `init`ed — its
/// settings' notify callback is null, so `setMode` mutates the field and stops
/// at the first `await` on a null prefs handle without scheduling a rebuild.
class _ModeSyncedToHarness extends StatelessWidget {
  const _ModeSyncedToHarness({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final appearance = context.read<StorageService>().appearance;
    final wanted = dark ? AppThemeMode.dark : AppThemeMode.light;
    if (appearance.mode != wanted) {
      unawaited(appearance.setMode(wanted));
    }
    return child;
  }
}

void main() {
  // StorageService's constructor kicks off an async _init() that resolves
  // path_provider; without the mock that future rejects with a
  // MissingPluginException and fails the test even though no build-time read
  // ever touched the result.
  setupPathProviderMock();

  testWidgets('General tab — wide (1440)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    addTearDown(storage.dispose);
    final systemPrompt = TextEditingController(
      text: 'You are a helpful assistant.',
    );
    addTearDown(systemPrompt.dispose);

    await expectThemedGoldens(
      tester,
      child: _host(storage, GeneralTab(systemPromptController: systemPrompt)),
      group: _group,
      name: 'general_wide',
      surface: const Size(1440, 2600),
      settle: false,
    );
    expect(find.byType(GeneralTab), findsOneWidget);
    expect(find.text('About & License'), findsOneWidget);
    expect(find.text('Chat Behavior & Display'), findsOneWidget);
    // The seeded system prompt reached the prompts section.
    expect(find.textContaining('You are a helpful assistant'), findsOneWidget);
  });

  testWidgets('General tab — phone (400)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    addTearDown(storage.dispose);
    final systemPrompt = TextEditingController(
      text: 'You are a helpful assistant.',
    );
    addTearDown(systemPrompt.dispose);

    await expectThemedGoldens(
      tester,
      child: _host(storage, GeneralTab(systemPromptController: systemPrompt)),
      group: _group,
      name: 'general_phone',
      surface: const Size(400, 3200),
      settle: false,
    );
    expect(find.byType(GeneralTab), findsOneWidget);
    // Same controls as the wide surface, reflowed — the One UI rule in pixels.
    expect(find.text('About & License'), findsOneWidget);
    expect(find.text('My messages on the right'), findsOneWidget);
  });

  testWidgets('Generation tab — wide (1440)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    addTearDown(storage.dispose);
    final banned = TextEditingController(text: '');
    addTearDown(banned.dispose);

    await expectThemedGoldens(
      tester,
      child: _host(storage, GenerationTab(bannedPhrasesController: banned)),
      group: _group,
      name: 'generation_wide',
      surface: const Size(1440, 2600),
      settle: false,
    );
    expect(find.byType(GenerationTab), findsOneWidget);
    expect(find.text('Max Output Tokens'), findsOneWidget);
    expect(find.text('Context Size'), findsOneWidget);
    expect(find.text('Stop Sequences'), findsOneWidget);
  });

  testWidgets('Generation tab — phone (400)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    addTearDown(storage.dispose);
    final banned = TextEditingController(text: '');
    addTearDown(banned.dispose);

    await expectThemedGoldens(
      tester,
      child: _host(storage, GenerationTab(bannedPhrasesController: banned)),
      group: _group,
      name: 'generation_phone',
      surface: const Size(400, 3200),
      settle: false,
    );
    expect(find.byType(GenerationTab), findsOneWidget);
    expect(find.text('Max Output Tokens'), findsOneWidget);
    expect(find.text('Banned Phrases'), findsOneWidget);
    expect(find.text('Output Sanitizer'), findsOneWidget);
  });

  testWidgets('Appearance tab — wide, full theme matrix', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    addTearDown(storage.dispose);

    await expectThemedGoldens(
      tester,
      child: _host(storage, const AppearanceTab()),
      group: _group,
      name: 'appearance_wide',
      surface: const Size(1440, 2600),
      settle: false,
      themes: _themeMatrix,
    );
    expect(find.byType(AppearanceTab), findsOneWidget);
    expect(find.text('Theme & Chrome'), findsOneWidget);
    // The three model-driven choices render with their seeded selections.
    // AppearanceCaption upper-cases its label, so the on-screen text is the
    // shouty form, not the widget's `label` argument.
    expect(find.text('MODE'), findsOneWidget);
    expect(find.text('UI FONT'), findsOneWidget);
    expect(find.text('CORNERS'), findsOneWidget);
    expect(find.byType(ThemeCardGrid), findsOneWidget);
  });

  testWidgets('Appearance tab — phone, full theme matrix', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    addTearDown(storage.dispose);

    await expectThemedGoldens(
      tester,
      child: _host(storage, const AppearanceTab()),
      group: _group,
      name: 'appearance_phone',
      surface: const Size(400, 3200),
      settle: false,
      themes: _themeMatrix,
    );
    expect(find.byType(AppearanceTab), findsOneWidget);
    expect(find.text('Theme & Chrome'), findsOneWidget);
    // The narrow branch of the tab's LayoutBuilder still carries the grid.
    expect(find.byType(ThemeCardGrid), findsOneWidget);
    expect(find.text('MODE'), findsOneWidget);
  });
}

/// The provider set the Settings tabs read at build, wrapped in the mode sync
/// so [ThemeCardGrid] paints the palettes the harness is on.
Widget _host(StorageService storage, Widget tab) => MultiProvider(
  providers: [
    ChangeNotifierProvider<StorageService>.value(value: storage),
    ChangeNotifierProvider<LLMProvider>(create: (_) => FakeLLMProvider()),
    ChangeNotifierProvider<ChatService>(create: (_) => FakeChatService()),
  ],
  child: _ModeSyncedToHarness(child: tab),
);
