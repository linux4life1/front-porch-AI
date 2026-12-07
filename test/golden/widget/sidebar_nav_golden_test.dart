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

// T2 batch A, row 3 — the app-level navigation Sidebar
// (lib/ui/widgets/sidebar.dart), the NavColors domain in pixels. The
// pre-#788 version of this file is in git history; this one runs on the
// REBUILT harness and carries the full theme matrix CLAUDE.md mandates for
// this surface: Porch light + dark, PLUS Midnight dark and High Contrast
// light + dark — the non-Porch-theme rule enforced in pixels.
//
// The Sidebar reads two providers at build time:
//   AppState      — Provider.of<AppState>(context) → selectedIndex
//   UpdateService — Consumer<UpdateService> → version text + update badge
// FakeAppState and FakeUpdateService (support/fakes.dart) supply both.
//
// The Sidebar Column contains a Spacer(), which requires a bounded height
// constraint, so the tree wraps it in SizedBox(width: 250, height: 700) —
// the same bound the sidebar's own width clamp (sidebarWidthFor, min 250)
// produces. Nav callback buttons (Navigator.push, url_launcher) are never
// invoked during a static golden — they fire only on tap.
//
// Cases:
//   sidebar_home          — selectedIndex 0 (Home highlighted)
//   sidebar_settings      — selectedIndex 3 (Settings highlighted)
//   sidebar_update_badge  — updateAvailable=true (badge icon shown)
//
// Quality guard: every body carries its own direct matcher(s) proving the
// surface rendered — `expectThemedGoldens` lives in the harness file and the
// census cannot resolve it cross-file (test/quality/ rule Z).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/providers/app_state.dart';
import 'package:front_porch_ai/services/update_service.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/sidebar.dart';

import '../support/creator_test_support.dart';
import '../support/fakes.dart';
import '../support/golden_app.dart';

/// The theme matrix for this surface: the default Porch light+dark pair plus
/// Midnight dark and High Contrast light+dark (COVERAGE.md row 3).
const _themeMatrix = <GoldenTheme>[
  (theme: AppThemeId.porch, brightness: Brightness.light),
  (theme: AppThemeId.porch, brightness: Brightness.dark),
  (theme: AppThemeId.midnight, brightness: Brightness.dark),
  (theme: AppThemeId.highContrast, brightness: Brightness.light),
  (theme: AppThemeId.highContrast, brightness: Brightness.dark),
];

Widget _sidebarTree({int selectedIndex = 0, bool updateAvailable = false}) {
  final appState = FakeAppState(selectedIndex: selectedIndex);
  final updateService = FakeUpdateService(updateAvailable: updateAvailable);
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AppState>.value(value: appState),
      ChangeNotifierProvider<UpdateService>.value(value: updateService),
    ],
    // SizedBox constrains height so the Column's Spacer has a bounded extent.
    child: const SizedBox(width: 250, height: 700, child: Sidebar()),
  );
}

void main() {
  setupPathProviderMock();

  testWidgets('Sidebar — Home selected (index 0)', (tester) async {
    await expectThemedGoldens(
      tester,
      child: _sidebarTree(),
      group: 'sidebar_nav',
      name: 'sidebar_home',
      surface: const Size(290, 740),
      themes: _themeMatrix,
    );
    expect(find.byType(Sidebar), findsOneWidget);
    expect(find.text('FRONT PORCH AI'), findsOneWidget);
    expect(find.text('Home'), findsWidgets);
    // No update pending on this body: the badge icon is absent.
    expect(find.byIcon(Icons.arrow_circle_up), findsNothing);
  });

  testWidgets('Sidebar — Settings selected (index 3)', (tester) async {
    await expectThemedGoldens(
      tester,
      child: _sidebarTree(selectedIndex: 3),
      group: 'sidebar_nav',
      name: 'sidebar_settings',
      surface: const Size(290, 740),
      themes: _themeMatrix,
    );
    expect(find.byType(Sidebar), findsOneWidget);
    expect(find.text('Settings'), findsWidgets);
    // The selected row's highlight is driven by selectedIndex; both the
    // version chip and the nav labels must have rendered.
    expect(find.text('v0.9.0'), findsOneWidget);
  });

  testWidgets('Sidebar — update available badge', (tester) async {
    await expectThemedGoldens(
      tester,
      child: _sidebarTree(updateAvailable: true),
      group: 'sidebar_nav',
      name: 'sidebar_update_badge',
      surface: const Size(290, 740),
      themes: _themeMatrix,
    );
    expect(find.byType(Sidebar), findsOneWidget);
    expect(find.byIcon(Icons.arrow_circle_up), findsOneWidget);
    expect(find.text('v0.9.0'), findsOneWidget);
  });
}
