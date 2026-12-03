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

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/ui/widgets/widgets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pump(
    WidgetTester tester, {
    List<String>? worn,
    List<String>? carrying,
    ValueChanged<List<String>>? onWornChanged,
    ValueChanged<List<String>>? onCarryingChanged,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: IdentityChipLists(
            worn: worn,
            carrying: carrying,
            onWornChanged: onWornChanged ?? (_) {},
            onCarryingChanged: onCarryingChanged ?? (_) {},
          ),
        ),
      ),
    ),
  );

  group('the section appears only when the caller wires it', () {
    testWidgets('both pairs present renders Wearing and Carrying', (t) async {
      await pump(t, worn: const [], carrying: const []);

      expect(find.text('Pockets & Wardrobe'), findsOneWidget);
      expect(find.text('WEARING'), findsOneWidget);
      expect(find.text('CARRYING'), findsOneWidget);
    });

    testWidgets('no values at all renders nothing', (t) async {
      await pump(t, worn: null, carrying: null);

      expect(find.text('Pockets & Wardrobe'), findsNothing);
      expect(find.byType(ChipListEditor), findsNothing);
    });

    testWidgets('half a pair is not enough', (t) async {
      await pump(t, worn: const [], carrying: null);

      expect(find.text('Pockets & Wardrobe'), findsNothing);
    });
  });

  group('existing items show as the text the author typed', () {
    testWidgets('condition is rendered inline, not dropped', (t) async {
      await pump(t, worn: const ['sundress (rain-soaked)'], carrying: const ['car keys']);

      expect(
        find.text('sundress (rain-soaked)'),
        findsOneWidget,
        reason:
            'the chip IS the display string — showing "sundress" alone '
            'would make the condition look lost even though the card kept it',
      );
      expect(find.text('car keys'), findsOneWidget);
    });
  });

  group('the chips actually work', () {
    testWidgets('typing an item reports it back to the caller', (t) async {
      List<String>? reported;
      await pump(t, worn: const [], carrying: const [], onWornChanged: (v) => reported = v);

      await t.tap(find.text('+ add').first);
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'flour-dusted apron (well-worn)');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();

      expect(reported, ['flour-dusted apron (well-worn)']);
    });

    testWidgets('the Carrying box is wired to its own callback', (t) async {
      List<String>? wornReported;
      List<String>? carryingReported;
      await pump(
        t,
        worn: const [],
        carrying: const [],
        onWornChanged: (v) => wornReported = v,
        onCarryingChanged: (v) => carryingReported = v,
      );

      await t.tap(find.text('+ add').last);
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'car keys');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();

      expect(carryingReported, ['car keys']);
      expect(wornReported, isNull, reason: 'typing into Carrying must not also report a Wearing change');
    });
  });
}
