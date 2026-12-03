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

import 'package:front_porch_ai/ui/pages/create_character_page.dart';

import '../support/creator_test_support.dart';
import '../support/golden_app.dart';

Future<void> _navigateTo(WidgetTester tester, int targetStep) async {
  const labels = ['Personality', 'Dialogue', 'Lorebook', 'Porch Life', 'Review & Create'];
  await tester.enterText(find.byType(TextFormField).first, 'Aria Vale');
  await tester.pump();
  for (var i = 0; i < targetStep; i++) {
    final next = find.text('Next: ${labels[i]}');
    await tester.ensureVisible(next);
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }
  const anchors = [
    'Define who your character is and the world they inhabit.',
    "Configure the character's opening message and example dialogue.",
    'Add world lore entries that inject context into conversations when keywords are detected.',
    'Wardrobe, likes, the story clock',
    'Review your character card. All fields are still editable before saving.',
  ];
  await tester.ensureVisible(find.textContaining(anchors[targetStep - 1]));
  await tester.pump();
}

void main() {
  setupPathProviderMock();

  testWidgets('CreateCharacterPage — step 1 Personality', (tester) async {
    await expectThemedGoldens(
      tester,
      childBuilder: () => CreateCharacterPage(key: UniqueKey()),
      group: 'manual_creator',
      name: 'step_1_personality',
      surface: const Size(1280, 900),
      settle: false,
      afterPump: (tester) => _navigateTo(tester, 1),
    );
  });

  testWidgets('CreateCharacterPage — step 2 Dialogue', (tester) async {
    await expectThemedGoldens(
      tester,
      childBuilder: () => CreateCharacterPage(key: UniqueKey()),
      group: 'manual_creator',
      name: 'step_2_dialogue',
      surface: const Size(1280, 900),
      settle: false,
      afterPump: (tester) => _navigateTo(tester, 2),
    );
  });

  testWidgets('CreateCharacterPage — step 3 Lorebook', (tester) async {
    await expectThemedGoldens(
      tester,
      childBuilder: () => CreateCharacterPage(key: UniqueKey()),
      group: 'manual_creator',
      name: 'step_3_lorebook',
      surface: const Size(1280, 900),
      settle: false,
      afterPump: (tester) => _navigateTo(tester, 3),
    );
  });

  testWidgets('CreateCharacterPage — step 4 Porch Life', (tester) async {
    await expectThemedGoldens(
      tester,
      childBuilder: () => CreateCharacterPage(key: UniqueKey()),
      group: 'manual_creator',
      name: 'step_4_realism',
      surface: const Size(1280, 900),
      settle: false,
      afterPump: (tester) => _navigateTo(tester, 4),
    );
  });

  testWidgets('CreateCharacterPage — step 5 Review & Create', (tester) async {
    await expectThemedGoldens(
      tester,
      childBuilder: () => CreateCharacterPage(key: UniqueKey()),
      group: 'manual_creator',
      name: 'step_5_review',
      surface: const Size(1280, 900),
      settle: false,
      afterPump: (tester) => _navigateTo(tester, 5),
    );
  });
}
