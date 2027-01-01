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
import 'package:front_porch_ai/services/chat/scene/scene_tokens.dart';
import 'package:front_porch_ai/services/chat/weather_engine.dart';
import '../support/oxygen_theme_fixture.dart';
import '../support/creator_test_support.dart';
import '../support/fakes.dart';
import '../support/golden_app.dart';

const oxygenModes = <GoldenTheme>[
  (theme: AppThemeId.oxygen, brightness: Brightness.dark),
  (theme: AppThemeId.oxygen, brightness: Brightness.light),
];
class _OxygenChat extends FakeChatService {
  _OxygenChat(CharacterCard card, List<ChatMessage> messages) : super(activeCharacter: card, messages: messages);
  @override
  List<ChatParticipant> get cast => [ChatParticipant(card: activeCharacter!, isHost: true)];
}
void main() {
  setupPathProviderMock();
  test('Oxygen actual canvas stops keep AA through all weather peak variants', () {
    var coveredCanvasCells = 0;
    var fogPeaks = 0;
    var cloudPeaks = 0;
    const dayparts = ['dawn', 'morning', 'late_morning', 'afternoon', 'evening', 'night'];
    for (final mode in oxygenModes) {
      final dark = mode.brightness == Brightness.dark;
      final p = dark ? mode.theme.palettes.dark : mode.theme.palettes.light;
      final canvas = [p.background, ...OxygenChrome.skyGradient(p, mode.brightness).colors];
      for (final daypart in dayparts) {
        for (final condition in WeatherCondition.values) {
          for (final temp in TempBand.values) {
            final s = SceneSim.resolve(daypart: daypart, condition: condition, temp: temp, dark: dark);
            for (final base in canvas) {
              coveredCanvasCells++;
              if (s.effects.fog) fogPeaks++;
              if (s.effects.clouds > 0) cloudPeaks++;
              final ground = s.compositeOver(base);
              final peaks = [ground, if (s.effects.clouds > 0) Color.alphaBlend(s.paints.cloud.withValues(alpha: s.paints.cloud.a * .75), ground), if (s.effects.fog) Color.alphaBlend(s.paints.fog.withValues(alpha: s.paints.fog.a * .5), ground)];
              for (final peak in peaks) {
                expect(contrastRatio(p.textPrimary, peak), greaterThanOrEqualTo(4.5), reason: '${mode.brightness} $daypart/$condition/$temp');
              }
            }
          }
        }
      }
    }
    expect(coveredCanvasCells, 2 * dayparts.length * WeatherCondition.values.length * TempBand.values.length * 4);
    expect(fogPeaks, greaterThan(0));
    expect(cloudPeaks, greaterThan(0));
  });
  testWidgets('production rail and character grid before/after optional Oxygen', (tester) async {
    final widget = await oxygenLibraryFixture(tester);
    await expectThemedGoldens(tester, child: widget, group: 'oxygen_theme', name: 'library', surface: const Size(1280, 820), themes: [...defaultGoldenThemes, ...oxygenModes]);
    expect(find.text('Aria Vale'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Search chats'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
    for (final mode in oxygenModes) {
      final p = mode.brightness == Brightness.dark ? mode.theme.palettes.dark : mode.theme.palettes.light;
      expect(OxygenChrome.panelGradient(p, mode.brightness).colors.first.a, 1.0);
      for (final fill in OxygenChrome.actionGradient(p, mode.brightness).colors) {
        expect(contrastRatio(p.onAccent, fill), greaterThanOrEqualTo(4.5));
      }
      for (final ground in [...OxygenChrome.skyGradient(p, mode.brightness).colors, ...OxygenChrome.panelGradient(p, mode.brightness, base: p.surface).colors]) {
        expect(contrastRatio(p.textSecondary, ground), greaterThanOrEqualTo(4.5));
        expect(contrastRatio(p.amber, ground), greaterThanOrEqualTo(4.5));
      }
    }
  });
  testWidgets('Oxygen is the eleventh gallery card and actual picker saves it', (tester) async {
    final storage = (await tester.runAsync(makeGoldenStorage))!;
    addTearDown(storage.dispose);
    final host = ChangeNotifierProvider<StorageService>.value(value: storage, child: Builder(builder: (context) => ThemeChrome.sky(context, const SingleChildScrollView(child: SettingsGroupCard(children: [ThemeCardGrid()])))));
    await pumpGolden(tester, host, brightness: Brightness.dark, surface: const Size(820, 900));
    final card = find.byKey(const ValueKey('theme-card-oxygen'));
    expect(card, findsOneWidget);
    await tester.ensureVisible(card);
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(storage.appearance.theme, AppThemeId.oxygen);
    expect(storage.appearance.ambientScene, AmbientScene.off);
    for (final mode in oxygenModes) {
      await tester.runAsync(() => storage.appearance.setMode(mode.brightness == Brightness.dark ? AppThemeMode.dark : AppThemeMode.light));
      await expectThemedGoldens(tester, child: host, group: 'oxygen_theme', name: 'picker', surface: const Size(820, 900), themes: [mode]);
      expect(card, findsOneWidget);
      expect(find.text('Oxygen'), findsOneWidget);
    }
  });
  testWidgets('production chat header and conversation before/after', (tester) async {
    final storage = (await tester.runAsync(makeGoldenStorage))!;
    final character = CharacterCard(name: 'Aria Vale');
    final lines = [
      ChatMessage(text: 'What do you know about the lighthouse?', sender: 'User', isUser: true),
      ChatMessage(text: 'Its lamp is lit every night, even when the sea is calm.', sender: 'Aria Vale', isUser: false),
    ];
    final chat = _OxygenChat(character, lines);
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
    for (final mode in [...defaultGoldenThemes, ...oxygenModes]) {
      await tester.runAsync(() async {
        await storage.appearance.setTheme(mode.theme);
        await storage.appearance.setMode(mode.brightness == Brightness.dark ? AppThemeMode.dark : AppThemeMode.light);
      });
      await expectThemedGoldens(tester, child: widget, group: 'oxygen_theme', name: 'chat', surface: const Size(900, 640), themes: [mode]);
      expect(find.text('Aria Vale'), findsWidgets);
      expect(find.byType(MessageBubble), findsNWidgets(2));
      final p = AppPalette.of(tester.element(find.byType(ChatPageAppBar)));
      final expected = mode.brightness == Brightness.dark ? mode.theme.palettes.dark : mode.theme.palettes.light;
      expect(p, expected, reason: 'capture only the fully settled selected theme');
    }
  });
  testWidgets('real WarmDialog folder prompt with opaque Oxygen before/after', (tester) async {
    final widget = Builder(builder: (context) => ThemeChrome.sky(context, Center(child: WarmDialog(
      title: 'New Folder',
      icon: Icons.create_new_folder,
      accent: AppColors.porchAmberOf(context),
      content: const TextField(decoration: InputDecoration(hintText: 'Folder name...')),
      actions: [warmDialogCancel(context), warmDialogConfirm(context, label: 'Create', onPressed: () {})],
    ))));
    await expectThemedGoldens(tester, child: widget, group: 'oxygen_theme', name: 'folder_dialog', surface: const Size(720, 560), themes: [...defaultGoldenThemes, ...oxygenModes]);
    expect(find.byType(WarmDialog), findsOneWidget);
    expect(find.text('New Folder'), findsOneWidget);
    expect(find.text('Create'), findsOneWidget);
    expect(AppPalette.of(tester.element(find.byType(WarmDialog))), AppThemeId.oxygen.palettes.light);
  });
}
