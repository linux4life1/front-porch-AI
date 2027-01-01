// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
@Tags(['golden'])
@TestOn('linux')
library;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/models/chat_message.dart';
import 'package:front_porch_ai/models/chat_participant.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/widgets/warm_dialog.dart';
import 'package:front_porch_ai/ui/chat_components/bubbles/message_bubble.dart';
import 'package:front_porch_ai/ui/settings/widgets/settings_group_card.dart';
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
class _AeroChat extends FakeChatService {
  _AeroChat(CharacterCard card, List<ChatMessage> messages) : super(activeCharacter: card, messages: messages);
  @override
  List<ChatParticipant> get cast => [ChatParticipant(card: activeCharacter!, isHost: true)];
}
void main() {
  setupPathProviderMock();
  testWidgets('production rail and character grid before/after optional Aero', (tester) async {
    final widget = await aeroLibraryFixture(tester);
    await expectThemedGoldens(tester, child: widget, group: 'aero_theme', name: 'library', surface: const Size(1280, 820), themes: [...defaultGoldenThemes, ...aeroModes]);
    expect(find.text('Aria Vale'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsWidgets);
    for (final mode in aeroModes) {
      final p = mode.brightness == Brightness.dark ? mode.theme.palettes.dark : mode.theme.palettes.light;
      expect(AeroChrome.panelGradient(p, mode.brightness).colors.first.a, lessThan(.65));
    }
  });
  testWidgets('Aero is the ninth gallery card and actual picker saves it', (tester) async {
    final storage = (await tester.runAsync(makeGoldenStorage))!;
    addTearDown(storage.dispose);
    final host = ChangeNotifierProvider<StorageService>.value(value: storage, child: Builder(builder: (context) => AeroChrome.sky(context, const SingleChildScrollView(child: SettingsGroupCard(children: [ThemeCardGrid()])))));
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
  testWidgets('production chat header and conversation before/after', (tester) async {
    final storage = (await tester.runAsync(makeGoldenStorage))!;
    final character = CharacterCard(name: 'Aria Vale');
    final lines = [
      ChatMessage(text: 'What do you know about the lighthouse?', sender: 'User', isUser: true),
      ChatMessage(text: 'Its lamp is lit every night, even when the sea is calm.', sender: 'Aria Vale', isUser: false),
    ];
    final chat = _AeroChat(character, lines);
    final tts = FakeTtsService();
    final persona = FakeUserPersonaService();
    addTearDown(storage.dispose); addTearDown(chat.dispose); addTearDown(tts.dispose); addTearDown(persona.dispose);
    final widget = MultiProvider(providers: [
      ChangeNotifierProvider<StorageService>.value(value: storage),
      ChangeNotifierProvider<ChatService>.value(value: chat),
      ChangeNotifierProvider<TtsService>.value(value: tts),
      ChangeNotifierProvider<UserPersonaService>.value(value: persona),
    ], child: Builder(builder: (context) => AeroChrome.sky(context, Column(children: [
      SizedBox(height: kToolbarHeight, child: ChatPageAppBar(chatService: chat, coverFor: (_, _) => null, sidebarOpen: false, onToggleSidebar: () {})),
      const SizedBox(height: 28),
      for (var i = 0; i < lines.length; i++)
        MessageBubble(message: lines[i], index: i, character: character, chatService: chat),
      const Spacer(),
    ]))));
    for (final mode in [...defaultGoldenThemes, ...aeroModes]) {
      await tester.runAsync(() async {
        await storage.appearance.setTheme(mode.theme);
        await storage.appearance.setMode(mode.brightness == Brightness.dark ? AppThemeMode.dark : AppThemeMode.light);
      });
      await expectThemedGoldens(tester, child: widget, group: 'aero_theme', name: 'chat', surface: const Size(900, 640), themes: [mode]);
      expect(find.text('Aria Vale'), findsWidgets);
      expect(find.byType(MessageBubble), findsNWidgets(2));
      final p = AppPalette.of(tester.element(find.byType(ChatPageAppBar)));
      final expected = mode.brightness == Brightness.dark ? mode.theme.palettes.dark : mode.theme.palettes.light;
      expect(p, expected, reason: 'capture only the fully settled selected theme');
    }
  });
  testWidgets('real WarmDialog folder prompt with glass before/after', (tester) async {
    final widget = Builder(builder: (context) => AeroChrome.sky(context, Center(child: WarmDialog(
      title: 'New Folder',
      icon: Icons.create_new_folder,
      accent: AppColors.porchAmberOf(context),
      content: const TextField(decoration: InputDecoration(hintText: 'Folder name...')),
      actions: [warmDialogCancel(context), warmDialogConfirm(context, label: 'Create', onPressed: () {})],
    ))));
    await expectThemedGoldens(tester, child: widget, group: 'aero_theme', name: 'folder_dialog', surface: const Size(720, 560), themes: [...defaultGoldenThemes, ...aeroModes]);
    expect(find.byType(WarmDialog), findsOneWidget);
    expect(find.text('New Folder'), findsOneWidget);
    expect(find.text('Create'), findsOneWidget);
    expect(AppPalette.of(tester.element(find.byType(WarmDialog))), AppThemeId.aero.palettes.light);
  });
}
