// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
@Tags(['golden'])
@TestOn('linux')
library;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/dialogs/tag_dialog.dart';
import 'package:front_porch_ai/ui/settings/tabs/appearance_tab/theme_card_grid.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/pages/chat_page_sidebar_host.dart';
import '../support/aero_theme_fixture.dart';
import '../support/creator_test_support.dart';
import '../support/fakes.dart';
import '../support/golden_app.dart';

const aeroModes = <GoldenTheme>[
  (theme: AppThemeId.aero, brightness: Brightness.dark),
  (theme: AppThemeId.aero, brightness: Brightness.light),
];
void main() {
  setupPathProviderMock();
  testWidgets('production rail and character grid before/after optional Aero', (tester) async {
    final widget = await aeroLibraryFixture(tester);
    await expectThemedGoldens(tester, child: widget, group: 'aero_theme', name: 'library', surface: const Size(1280, 820), themes: [...defaultGoldenThemes, ...aeroModes]);
    expect(find.text('Aria Vale'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
  });
  testWidgets('Aero is the ninth gallery card and actual picker saves it', (tester) async {
    final storage = (await tester.runAsync(makeGoldenStorage))!;
    addTearDown(storage.dispose);
    final host = ChangeNotifierProvider<StorageService>.value(value: storage, child: const SingleChildScrollView(child: ThemeCardGrid()));
    await pumpGolden(tester, host, brightness: Brightness.dark, surface: const Size(820, 900));
    final card = find.byKey(const ValueKey('theme-card-aero'));
    expect(card, findsOneWidget);
    await tester.ensureVisible(card);
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(storage.appearance.theme, AppThemeId.aero);
    expect(storage.appearance.ambientScene, AmbientScene.off);
    for (final mode in aeroModes) {
      await tester.runAsync(() => storage.appearance.setMode(mode.brightness == Brightness.dark ? AppThemeMode.dark : AppThemeMode.light));
      await expectThemedGoldens(tester, child: host, group: 'aero_theme', name: 'picker', surface: const Size(820, 900), themes: [mode]);
      expect(card, findsOneWidget);
      expect(find.text('Aero'), findsOneWidget);
    }
  });
  testWidgets('production chat header and glass tag dialog before/after', (tester) async {
    final chat = FakeChatService(activeCharacter: CharacterCard(name: 'Aria Vale'));
    addTearDown(chat.dispose);
    final widget = Column(children: [
      ChatPageAppBar(chatService: chat, coverFor: (_, _) => null, sidebarOpen: false, onToggleSidebar: () {}),
      Expanded(child: Builder(builder: (context) => AeroChrome.sky(context, Center(child: TagDialog(character: CharacterCard(name: 'Aria Vale', tags: ['mystery'])))))),
    ]);
    await expectThemedGoldens(tester, child: widget, group: 'aero_theme', name: 'chat_header_dialog', surface: const Size(720, 560), themes: [...defaultGoldenThemes, ...aeroModes], settle: false);
    expect(find.byType(ChatPageAppBar), findsOneWidget);
    expect(find.text('Save Tags'), findsOneWidget);
  });
}
