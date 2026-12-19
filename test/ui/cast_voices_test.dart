// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/ui/dialogs/cast_voices.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

import '../helpers/reprocess_needs_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupReprocessPathProviderMock();
  late ReprocessHarness h;
  late TtsService tts;
  const line = 'The station clock strikes. “Last train,” calls Cap. “Wait!”';
  const cast = ScenarioCast(mode: 'suggest', roles: [VoiceRole('a', 'Captain', 'Cap', 'af_bella'), VoiceRole('b', 'Owen', '', 'am_adam')]);
  setUp(() async {
    h = ReprocessHarness();
    await h.boot(quiet: false);
    tts = TtsService(h.storage, VoiceManager(h.storage));
    final card = CharacterCard(name: 'Night Depot', firstMessage: line, scenario: 'A station')
      ..setScenarioCard(true, '')
      ..voiceCast = cast;
    await h.repo.addCharacter(card);
    await h.chat.setActiveCharacter(card);
  });
  tearDown(() async {
    tts.dispose();
    await h.dispose();
  });

  Future<void> open(
    WidgetTester t, {
    bool chat = false,
    ScenarioCast initial = cast,
    String text = line,
    Brightness brightness = Brightness.light,
    double height = 880,
  }) async {
    t.view.physicalSize = Size(960, height);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final theme = AppTheme.build(
      palettes: AppThemeId.slate.palettes,
      brightness: brightness,
      font: UiFont.inter,
      corners: UiCorners.standard,
    );
    final opening = TextEditingController(text: text);
    addTearDown(opening.dispose);
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<TtsService>.value(value: tts),
          ChangeNotifierProvider<StorageService>.value(value: h.storage),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme,
          home: Scaffold(
            body: Center(
              child: chat
                  ? CastMessageButton(chat: h.chat, message: h.chat.messages.last)
                  : CastEditorButton(cast: initial, opening: opening, narrator: '', onChanged: (_) {}),
            ),
          ),
        ),
      ),
    );
    await t.tap(chat ? find.byTooltip('Cast voices') : find.byType(CastEditorButton));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  testWidgets('empty disabled opening remains usable in a short window', (t) async {
    await open(t, initial: const ScenarioCast(), height: 440, text: '');
    expect(find.text('Add speaker'), findsOneWidget);
    expect(find.textContaining('Enable text-to-speech'), findsOneWidget);
    await t.tap(find.text('Add speaker'));
    await t.pumpAndSettle();
    expect(find.text('Speaker'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(find.byType(CastVoicesDialog), findsNothing);
  });
  testWidgets('missing voice and one suggestion per speaker', (t) async {
    await open(
      t,
      initial: const ScenarioCast(mode: 'suggest', roles: [VoiceRole('a', 'Captain', 'Cap', 'missing')]),
      text: 'Mara: Stop!\nMara: Wait!',
    );
    expect(find.textContaining('Unavailable'), findsOneWidget);
    await t.tap(find.text('Add Mara'));
    await t.pumpAndSettle();
    expect(find.text('Add Mara'), findsNothing);
    expect(find.text('Remove speaker'), findsOneWidget);
  });
  for (final mode in Brightness.values) {
    for (final chat in [false, true]) {
      testWidgets('assigned cast $mode chat=$chat', (t) async {
        await open(t, chat: chat, brightness: mode);
        expect(find.text('Bella'), findsOneWidget);
        expect(find.text('Adam'), findsOneWidget);
        expect(find.text(chat ? 'Save for chat' : 'Apply voices'), findsOneWidget);
        expect(find.text(chat ? 'Preview reply' : 'Preview opening'), findsOneWidget);
        await t.tap(find.text('Cancel'));
        await t.pumpAndSettle();
      });
    }
  }
}
