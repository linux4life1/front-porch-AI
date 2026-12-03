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

  Future<void> pumpForm(WidgetTester tester, {List<String>? ambitions = const []}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RealismFormSection(
              enabled: true,
              onEnabledChanged: (_) {},
              timeOfDay: 'morning',
              onTimeOfDayChanged: (_) {},
              dayCount: 1,
              onDayCountChanged: (_) {},
              shortTermBond: 0,
              onShortTermBondChanged: (_) {},
              longTermBond: 0,
              onLongTermBondChanged: (_) {},
              trustLevel: 0,
              onTrustLevelChanged: (_) {},
              emotion: '',
              onEmotionChanged: (_) {},
              emotionIntensity: 'mild',
              onEmotionIntensityChanged: (_) {},
              chaosModeEnabled: false,
              onChaosModeChanged: (_) {},
              ambitions: ambitions,
              onAmbitionsChanged: ambitions == null ? null : (_) {},
              realismVerificationEnabled: false,
              onRealismVerificationChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the character editor no longer offers a Current Task box', (tester) async {
    await pumpForm(tester);

    expect(
      find.textContaining('Current task', findRichText: true),
      findsNothing,
      reason:
          'the authoring surface is retired — a label left behind would '
          'still invite authors to bake a per-chat errand into the card',
    );
    expect(find.text('Current Task / Quest'), findsNothing);
    expect(
      find.textContaining('Find the missing artifact'),
      findsNothing,
      reason:
          'the placeholder taught the wrong lesson: it offered a per-chat '
          'errand as an example of a permanent card property',
    );
    expect(find.textContaining('initial quest or objective when a new conversation'), findsNothing);
  });

  testWidgets('Ambitions is what stands in its place', (tester) async {
    await pumpForm(tester, ambitions: const ['open her own bakery']);

    expect(find.text('Ambitions'), findsOneWidget);
    expect(find.text('open her own bakery'), findsOneWidget);
    expect(
      find.byType(ChipListEditor),
      findsOneWidget,
      reason:
          'chips, not a newline-encoded textarea — the whole point of the '
          'replacement',
    );
  });

  testWidgets('surfaces with no ambitions state render neither box', (tester) async {
    await pumpForm(tester, ambitions: null);

    expect(find.byType(ChipListEditor), findsNothing);
    expect(find.textContaining('Current task'), findsNothing);
  });
}
