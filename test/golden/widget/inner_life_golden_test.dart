// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

@Tags(['golden'])
@TestOn('linux')
library;

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:front_porch_ai/services/storage/settings/ui_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/settings/tabs/inner_life_settings.dart';
import 'package:front_porch_ai/ui/chat_components/sidebar/character_state/inner_life_row.dart';

import '../support/golden_app.dart';

void main() {
  test(
    'Character State places the disclosure after bond in new and saved layouts',
    () async {
      final ui = UiSettings();
      const leaves = ['bond_bars', 'inner_life', 'needs', 'time'];
      expect(ui.sidebarLeafOrderFor('character_state', leaves), leaves);
      SharedPreferences.setMockInitialValues({
        ui.k('sidebar_leaf_order_character_state'):
            '["time","bond_bars","needs"]',
      });
      ui.initializeBase(await SharedPreferences.getInstance(), () {});
      ui.loadSidebarLayout();
      expect(ui.sidebarLeafOrderFor('character_state', leaves), [
        'time',
        'bond_bars',
        'inner_life',
        'needs',
      ]);
      expect(ui.sidebarLeafOrderFor('character_state', ['bond_bars', 'time']), [
        'time',
        'bond_bars',
      ]);
      await ui.setSidebarLeafOrder('character_state', [
        'inner_life',
        'time',
        'needs',
        'bond_bars',
      ]);
      ui.loadSidebarLayout();
      expect(
        ui.sidebarLeafOrderFor('character_state', leaves).first,
        'inner_life',
      );
    },
  );
  testWidgets('Inner Life controls and collapsed Character State disclosure', (
    tester,
  ) async {
    const line = 'fear · moderate · private — losing our Sunday mornings';
    await expectThemedGoldens(
      tester,
      group: 'inner_life',
      name: 'settings_and_state',
      surface: const Size(640, 490),
      themes: const [
        (theme: AppThemeId.slate, brightness: Brightness.light),
        (theme: AppThemeId.slate, brightness: Brightness.dark),
      ],
      childBuilder: () => Column(
        key: UniqueKey(),
        mainAxisSize: MainAxisSize.min,
        children: [
          InnerLifeSettings(
            enabled: true,
            reveal: true,
            signal: null,
            onEnable: (_) {},
            onReveal: (_) {},
          ),
          const SizedBox(height: 32),
          const SizedBox(width: 320, child: InnerLifeRow(lines: [line])),
        ],
      ),
      afterPump: (tester) async {
        expect(find.text(line), findsNothing);
        await tester.tap(find.byType(InnerLifeRow));
        await tester.pumpAndSettle();
        expect(find.text(line), findsOneWidget);
        expect(find.text('Show inner feelings'), findsOneWidget);
      },
    );
  });
}
