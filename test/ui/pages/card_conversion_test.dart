// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/pages/edit_character_page.dart';

import '../../golden/support/fakes.dart';
import '../../golden/support/fakes_storage.dart';
import '../../helpers/double_tap.dart';

class _Library extends FakeCharacterRepository {
  @override
  File? coverImageFileFor(CharacterCard card) => null;
}

void main() {
  late CharacterCard card;
  late int writes;
  setUp(() {
    card = CharacterCard(name: 'Lantern Station')
      ..setBotCard(true, 'Offer one hint.');
    writes = 0;
  });

  Future<void> open(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<CharacterRepository>(
            create: (_) => _Library(),
          ),
          ChangeNotifierProvider<ChatService>(create: (_) => FakeChatService()),
          ChangeNotifierProvider<StorageService>(
            create: (_) => FakeStorageService(),
          ),
          ChangeNotifierProvider<WorldRepository>(
            create: (_) => FakeWorldRepository(),
          ),
        ],
        child: MaterialApp(
          home: EditCharacterPage(
            character: card,
            onSaveOverride: (_) async {
              writes++;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> select(WidgetTester tester, String label) async {
    await tester.tap(find.byType(DropdownButton<bool>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  testWidgets('discard one inactive set without removing the other', (
    tester,
  ) async {
    card.saveCardType(
      CardMode.character,
      behavior: 'Bot only.',
      facilitation: 'Scene only.',
      keepInactiveRules: true,
    );
    await open(tester);
    expect(find.text('Keep Scenario rules'), findsOneWidget);
    await tester.tap(find.text('Keep Bot instructions'));
    await tester.pumpAndSettle();
    expect(
      find.text('Saving will remove these instructions from the card.'),
      findsOneWidget,
    );
    await doubleTapNoFrame(tester, find.text('Save'));
    await tester.pump();
    expect(writes, 1);
    expect(card.editorRulesFor(CardMode.bot), isEmpty);
    expect(card.editorRulesFor(CardMode.scenario), 'Scene only.');
  });

  for (final keep in [true, false]) {
    testWidgets(
      'changing destinations respects Keep Bot instructions = $keep',
      (tester) async {
        await open(tester);
        await select(tester, 'Character');
        final option = find.widgetWithText(
          CheckboxListTile,
          'Keep Bot instructions',
        );
        expect(tester.widget<CheckboxListTile>(option).value, isTrue);
        if (!keep) await tester.tap(option);
        await select(tester, 'Scenario');
        expect(tester.widget<CheckboxListTile>(option).value, keep);
        expect(card.isBotCard, isTrue);
        expect(find.text('Facilitation rules'), findsOneWidget);
        await doubleTapNoFrame(tester, find.text('Save'));
        await tester.pump();
        expect(writes, 1);
        expect(card.cardMode, CardMode.scenario);
        expect(card.behaviorInstructions, isEmpty);
        expect(
          card.editorRulesFor(CardMode.bot),
          keep ? 'Offer one hint.' : '',
        );
      },
    );
  }
}
