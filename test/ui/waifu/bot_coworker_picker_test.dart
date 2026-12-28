// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/waifu/waifu_wizard_page.dart';

void main() {
  late Directory folder;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('bot_coworker_');
  });
  tearDown(() => folder.delete(recursive: true));

  testWidgets('a Bot can sit down as the project coworker', (tester) async {
    final coach = CharacterCard(name: 'Juniper', scenario: 'README coaching.')
      ..setBotCard(true, 'Ask one question.');
    WaifuSession? session;
    await tester.pumpWidget(
      MaterialApp(
        home: WaifuWizardPage(
          characters: [coach],
          toolsSupported: true,
          isLocalBackend: false,
          backendLabel: 'test-model',
          initialFolder: folder.path,
          onSatDown: (value) => session = value,
          listDirectory: (path) async => WaifuFolderListing(
            path: path,
            parentPath: null,
            directories: const [],
            projectHints: const ['pubspec.yaml'],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('waifu-use-folder')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Juniper'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('waifu-wizard-next')));
    await tester.pumpAndSettle();
    final consent = find.byKey(const Key('waifu-honesty-checkbox'));
    await tester.scrollUntilVisible(consent, 250);
    await tester.tap(consent);
    await tester.pumpAndSettle();
    final confirm = find.byKey(const Key('waifu-sit-down-confirm'));
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(session?.coworker.isBotCard, isTrue);
    expect(session?.coworker.scenario, 'README coaching.');
    expect(session?.pathMode, WaifuPathMode.folderJail);
  });

  testWidgets(
    'the picker says what Bot cards bring; a plain coworker stays plain',
    (tester) async {
      final bot = CharacterCard(name: 'Juniper', scenario: 'README coaching.')
        ..setBotCard(true, 'Ask one question.');
      final plain = CharacterCard(
        name: 'Rowan',
        description: 'A patient gardener.',
      );
      WaifuSession? session;
      await tester.pumpWidget(
        MaterialApp(
          home: WaifuWizardPage(
            characters: [bot, plain],
            toolsSupported: true,
            isLocalBackend: false,
            backendLabel: 'test-model',
            initialFolder: folder.path,
            onSatDown: (value) => session = value,
            listDirectory: (path) async => WaifuFolderListing(
              path: path,
              parentPath: null,
              directories: const [],
              projectHints: const ['pubspec.yaml'],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('waifu-use-folder')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Bot cards bring their role'), findsOneWidget);

      await tester.tap(find.text('Rowan'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('waifu-wizard-next')));
      await tester.pumpAndSettle();
      final consent = find.byKey(const Key('waifu-honesty-checkbox'));
      await tester.scrollUntilVisible(consent, 250);
      await tester.tap(consent);
      await tester.pumpAndSettle();
      final confirm = find.byKey(const Key('waifu-sit-down-confirm'));
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pumpAndSettle();

      expect(session?.coworker.isBotCard, isFalse);
      expect(session?.coworker.behaviorInstructions, isEmpty);
    },
  );
}
