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
import '../support/aqua_theme_fixture.dart';
import '../support/creator_test_support.dart';
import '../support/fakes.dart';
import '../support/golden_app.dart';

const aquaModes = <GoldenTheme>[
  (theme: AppThemeId.aqua, brightness: Brightness.dark),
  (theme: AppThemeId.aqua, brightness: Brightness.light),
];
class _AquaChat extends FakeChatService {
  _AquaChat(CharacterCard card, List<ChatMessage> messages) : super(activeCharacter: card, messages: messages);
  @override
  List<ChatParticipant> get cast => [ChatParticipant(card: activeCharacter!, isHost: true)];
}
void main() {
  setupPathProviderMock();
  testWidgets('production rail and character grid before/after optional Aqua', (tester) async {
    final widget = await aquaLibraryFixture(tester);
    await expectThemedGoldens(tester, child: widget, group: 'aqua_theme', name: 'library', surface: const Size(1280, 820), themes: [...defaultGoldenThemes, ...aquaModes]);
    expect(find.text('Aria Vale'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Search chats'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
    for (final mode in aquaModes) {
      final p = mode.brightness == Brightness.dark ? mode.theme.palettes.dark : mode.theme.palettes.light;
      expect(AquaChrome.panelGradient(p, mode.brightness).colors.first.a, 1.0);
      for (final fill in AquaChrome.actionGradient(p, mode.brightness).colors) {
        expect(contrastRatio(AquaChrome.jewelInk(p), fill), greaterThanOrEqualTo(4.5));
      }
      for (final ground in [...AquaChrome.skyGradient(p, mode.brightness).colors, ...AquaChrome.metalGradient(p, mode.brightness).colors]) {
        final striped = Color.alphaBlend(AquaChrome.stripeInk(p, mode.brightness), ground);
        expect(contrastRatio(p.textSecondary, striped), greaterThanOrEqualTo(4.5));
        expect(contrastRatio(p.amber, striped), greaterThanOrEqualTo(4.5));
      }
    }
  });
  testWidgets('Aqua is the tenth gallery card and actual picker saves it', (tester) async {
    final storage = (await tester.runAsync(makeGoldenStorage))!;
    addTearDown(storage.dispose);
    final host = ChangeNotifierProvider<StorageService>.value(value: storage, child: Builder(builder: (context) => ThemeChrome.sky(context, const SingleChildScrollView(child: SettingsGroupCard(children: [ThemeCardGrid()])))));
    await pumpGolden(tester, host, brightness: Brightness.dark, surface: const Size(820, 900));
    final card = find.byKey(const ValueKey('theme-card-aqua'));
    expect(card, findsOneWidget);
    await tester.ensureVisible(card);
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(storage.appearance.theme, AppThemeId.aqua);
    expect(storage.appearance.ambientScene, AmbientScene.off);
    for (final mode in aquaModes) {
      await tester.runAsync(() => storage.appearance.setMode(mode.brightness == Brightness.dark ? AppThemeMode.dark : AppThemeMode.light));
      await expectThemedGoldens(tester, child: host, group: 'aqua_theme', name: 'picker', surface: const Size(820, 900), themes: [mode]);
      expect(card, findsOneWidget);
      expect(find.text('Aqua'), findsOneWidget);
    }
  });
  testWidgets('production chat header and conversation before/after', (tester) async {
    final storage = (await tester.runAsync(makeGoldenStorage))!;
    final character = CharacterCard(name: 'Aria Vale');
    final lines = [
      ChatMessage(text: 'What do you know about the lighthouse?', sender: 'User', isUser: true),
      ChatMessage(text: 'Its lamp is lit every night, even when the sea is calm.', sender: 'Aria Vale', isUser: false),
    ];
    final chat = _AquaChat(character, lines);
    final tts = FakeTtsService();
    final persona = FakeUserPersonaService();
    addTearDown(storage.dispose); addTearDown(chat.dispose); addTearDown(tts.dispose); addTearDown(persona.dispose);
    final widget = MultiProvider(providers: [
      ChangeNotifierProvider<StorageService>.value(value: storage),
      ChangeNotifierProvider<ChatService>.value(value: chat),
      ChangeNotifierProvider<TtsService>.value(value: tts),
      ChangeNotifierProvider<UserPersonaService>.value(value: persona),
    ], child: Builder(builder: (context) => ThemeChrome.sky(context, Column(children: [
      SizedBox(height: kToolbarHeight, child: ChatPageAppBar(chatService: chat, coverFor: (_, _) => null, sidebarOpen: false, onToggleSidebar: () {})),
      const SizedBox(height: 28),
      for (var i = 0; i < lines.length; i++)
        MessageBubble(message: lines[i], index: i, character: character, chatService: chat),
      const Spacer(),
    ]))));
    for (final mode in [...defaultGoldenThemes, ...aquaModes]) {
      await tester.runAsync(() async {
        await storage.appearance.setTheme(mode.theme);
        await storage.appearance.setMode(mode.brightness == Brightness.dark ? AppThemeMode.dark : AppThemeMode.light);
      });
      await expectThemedGoldens(tester, child: widget, group: 'aqua_theme', name: 'chat', surface: const Size(900, 640), themes: [mode]);
      expect(find.text('Aria Vale'), findsWidgets);
      expect(find.byType(MessageBubble), findsNWidgets(2));
      final p = AppPalette.of(tester.element(find.byType(ChatPageAppBar)));
      final expected = mode.brightness == Brightness.dark ? mode.theme.palettes.dark : mode.theme.palettes.light;
      expect(p, expected, reason: 'capture only the fully settled selected theme');
    }
  });
  testWidgets('real WarmDialog folder prompt with opaque Aqua before/after', (tester) async {
    final widget = Builder(builder: (context) => ThemeChrome.sky(context, Center(child: WarmDialog(
      title: 'New Folder',
      icon: Icons.create_new_folder,
      accent: AppColors.porchAmberOf(context),
      content: const TextField(decoration: InputDecoration(hintText: 'Folder name...')),
      actions: [warmDialogCancel(context), warmDialogConfirm(context, label: 'Create', onPressed: () {})],
    ))));
    await expectThemedGoldens(tester, child: widget, group: 'aqua_theme', name: 'folder_dialog', surface: const Size(720, 560), themes: [...defaultGoldenThemes, ...aquaModes]);
    expect(find.byType(WarmDialog), findsOneWidget);
    expect(find.text('New Folder'), findsOneWidget);
    expect(find.text('Create'), findsOneWidget);
    expect(AppPalette.of(tester.element(find.byType(WarmDialog))), AppThemeId.aqua.palettes.light);
  });
}
