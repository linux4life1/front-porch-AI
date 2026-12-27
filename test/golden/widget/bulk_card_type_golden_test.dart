// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

@Tags(['golden'])
@TestOn('linux')
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/card_mode.dart';
import 'package:front_porch_ai/ui/pages/home/home_actions/home_bulk_card_type.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

import '../support/golden_app.dart';

void main() {
  testWidgets(
    'a mixed library and group selection explains the scope before saving',
    (tester) async {
      await expectThemedGoldens(
        tester,
        child: BulkCardTypeDialog(
          cards: 7,
          members: 3,
          hidden: 2,
          apply: (_, _) async => [],
          onComplete: () {},
        ),
        group: 'home',
        name: 'bulk_card_type',
        surface: const Size(620, 510),
        themes: const [
          ...defaultGoldenThemes,
          (theme: AppThemeId.slate, brightness: Brightness.dark),
          (theme: AppThemeId.slate, brightness: Brightness.light),
        ],
      );
      expect(find.text('Change card type'), findsOneWidget);
      expect(
        find.text('7 library cards and 3 private group members'),
        findsOneWidget,
      );
      expect(find.textContaining('including in exports'), findsOneWidget);
    },
  );

  testWidgets(
    'short windows keep the confirmation action reachable with the Scenario hint',
    (tester) async {
      await expectThemedGoldens(
        tester,
        childBuilder: () => BulkCardTypeDialog(
          key: UniqueKey(),
          cards: 0,
          members: 3,
          hidden: 0,
          apply: (_, _) async => [],
          onComplete: () {},
        ),
        group: 'home',
        name: 'bulk_card_type_short',
        surface: const Size(620, 400),
        afterPump: (tester) async {
          await tester.tap(find.byType(DropdownButtonFormField<CardMode>));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Scenario').last);
          await tester.pumpAndSettle();
        },
      );
      expect(find.text('Change to Scenario').hitTestable(), findsOneWidget);
      expect(find.textContaining('Player mode'), findsOneWidget);
    },
  );
}
