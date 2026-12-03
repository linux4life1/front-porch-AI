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

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/providers/app_state.dart';
import 'package:front_porch_ai/services/update_service.dart';
import 'package:front_porch_ai/ui/widgets/sidebar.dart';

import '../support/creator_test_support.dart';
import '../support/fakes.dart';
import '../support/golden_app.dart';

Widget _sidebarTree({int selectedIndex = 0, bool updateAvailable = false}) {
  final appState = FakeAppState(selectedIndex: selectedIndex);
  final updateService = FakeUpdateService(updateAvailable: updateAvailable);
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AppState>.value(value: appState),
      ChangeNotifierProvider<UpdateService>.value(value: updateService),
    ],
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
    );
  });

  testWidgets('Sidebar — Settings selected (index 3)', (tester) async {
    await expectThemedGoldens(
      tester,
      child: _sidebarTree(selectedIndex: 3),
      group: 'sidebar_nav',
      name: 'sidebar_settings',
      surface: const Size(290, 740),
    );
  });

  testWidgets('Sidebar — update available badge', (tester) async {
    await expectThemedGoldens(
      tester,
      child: _sidebarTree(updateAvailable: true),
      group: 'sidebar_nav',
      name: 'sidebar_update_badge',
      surface: const Size(290, 740),
    );
  });
}
