// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/ui/pages/create_character_page/creator_form_fields.dart';

import 'e2e_sandbox.dart';

// AnimatedSwitcher keeps the outgoing step's editors mounted. Field order
// in the widget tree is unreliable until the transition has finished.
Finder creatorField(String label) => find.descendant(
  of: find.byWidgetPredicate(
    (w) => w is CreatorExpandableField && w.label == label,
    description: 'creator field "$label"',
  ),
  matching: find.byType(TextField),
);

Future<void> enterCreatorField(
  WidgetTester tester,
  String label,
  String text,
) async {
  final field = creatorField(label);
  await pumpUntilFound(tester, field);
  await tester.enterText(field, text);
  expect(tester.widget<TextField>(field).controller!.text, text);
}
