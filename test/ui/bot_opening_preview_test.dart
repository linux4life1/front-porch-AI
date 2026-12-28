// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:front_porch_ai/models/card_mode.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/ui/chat_components/bubbles/styled_chat_message.dart';
import 'package:front_porch_ai/ui/pages/create_character_page/create_character_draft.dart';
import 'package:front_porch_ai/ui/pages/create_character_page/creator_review_step.dart';

import '../../integration_test/support/e2e_sandbox.dart';

void main() {
  late StorageService storage;
  setUp(() async {
    final root = await Directory.systemTemp.createTemp('bot_opening_preview_');
    final original = PathProviderPlatform.instance;
    PathProviderPlatform.instance = SandboxPathProvider(root.path);
    SharedPreferences.setMockInitialValues({});
    storage = StorageService();
    addTearDown(() async {
      PathProviderPlatform.instance = original;
      await root.delete(recursive: true);
    });
    await storage.initialized;
  });
  testWidgets('Bot review previews the first alternate with active names', (
    tester,
  ) async {
    final draft = CreateCharacterDraft()..cardMode = CardMode.bot;
    addTearDown(draft.dispose);
    draft.nameController.text = 'Juniper';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChangeNotifierProvider.value(
            value: storage,
            child: StatefulBuilder(
              builder: (context, refresh) => CreatorReviewStep(
                draft: draft,
                onChanged: () => refresh(() {}),
                onCreate: () {},
                onBackToEdit: () {},
              ),
            ),
          ),
        ),
      ),
    );
    final add = find.text('Add Greeting');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    final controller = draft.altGreetingControllers.single;
    final field = find.byWidgetPredicate(
      (widget) => widget is TextField && widget.controller == controller,
    );
    await tester.ensureVisible(field);
    await tester.enterText(field, 'Hello {{user}}, I am {{char}}.');
    await tester.pumpAndSettle();
    final preview = find.text('Opening preview');
    await tester.ensureVisible(preview);
    await tester.tap(preview);
    await tester.pumpAndSettle();
    final bubble = tester.widget<StyledChatMessage>(
      find.byType(StyledChatMessage),
    );
    expect(bubble.text, 'Hello User, I am Juniper.');
    expect(bubble.plainProse, isTrue);
    final remove = find.byTooltip('Remove greeting 1');
    await tester.ensureVisible(remove);
    await tester.tap(remove);
    await tester.pumpAndSettle();
    expect(draft.altGreetingControllers, isEmpty);
    expect(preview, findsNothing);
  });

  // One pump per test: two trees in one body leave the first tree's timers
  // pending past disposal.
  testWidgets('Review keeps the Example Dialogue label for ordinary cards', (
    tester,
  ) async {
    final draft = CreateCharacterDraft();
    addTearDown(draft.dispose);
    draft.nameController.text = 'Juniper';
    draft.exampleDialogueController.text =
        '<START>\n{{user}}: Hi\nJuniper: Hello.';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChangeNotifierProvider.value(
            value: storage,
            child: StatefulBuilder(
              builder: (context, refresh) => CreatorReviewStep(
                draft: draft,
                onChanged: () => refresh(() {}),
                onCreate: () {},
                onBackToEdit: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Let the controller's 300ms spell debounce fire; a pending timer fails
    // the disposal invariant.
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Example Dialogue'), findsOneWidget);
    // The Bot-only label and the Bot greeting row must not leak into an
    // ordinary card's review.
    expect(find.text('Reply examples'), findsNothing);
    expect(find.text('Add Greeting'), findsNothing);
  });

  testWidgets('Review labels the examples field Reply examples for a Bot', (
    tester,
  ) async {
    final draft = CreateCharacterDraft()..cardMode = CardMode.bot;
    addTearDown(draft.dispose);
    draft.nameController.text = 'Juniper';
    draft.exampleDialogueController.text =
        '<START>\n{{user}}: Hi\nJuniper: Hello.';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChangeNotifierProvider.value(
            value: storage,
            child: StatefulBuilder(
              builder: (context, refresh) => CreatorReviewStep(
                draft: draft,
                onChanged: () => refresh(() {}),
                onCreate: () {},
                onBackToEdit: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Reply examples'), findsOneWidget);
    expect(find.text('Example Dialogue'), findsNothing);
  });
}
