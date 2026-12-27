// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:front_porch_ai/ui/settings/tabs/voice_media_tab/expressive_speech.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:front_porch_ai/models/zonos_accent.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/storage/settings/tts_settings.dart';
import 'package:front_porch_ai/services/tts_service.dart';
import 'package:front_porch_ai/ui/dialogs/tts_settings/openai_tts_settings.dart';
import 'package:front_porch_ai/ui/settings/tabs/voice_media_tab.dart';
import 'package:front_porch_ai/services/tts/voice_creation/voice_creation.dart';
import 'package:provider/provider.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/golden_app.dart';

class _SavedVoices extends Fake implements VoiceCreation {
  @override
  bool get supported => false;
  @override
  Future<void> refresh() async {}
}

class _InstalledVoice extends Fake with ChangeNotifier implements TtsService {
  @override
  bool get supportsZonos => true;
  @override
  final voiceCreation = _SavedVoices();
  @override
  bool get hasZonosPack => true;
  @override
  bool get supportsDelivery => true;
  @override
  String? currentMessageId;
  @override
  String? get lastError => null;
  final example = Completer<void>();
  @override
  Future<void> previewZonosVoice(
    String? voiceKey,
    ZonosAccent? accent, {
    required String messageId,
    required bool Function() isOpen,
    bool expression = false,
  }) async {
    if (!expression || !isOpen()) throw StateError('Expected expression preview');
    currentMessageId = messageId;
    await example.future;
    currentMessageId = null;
  }

  @override
  Future<void> stop() async => example.complete();
}

Future<void> _capture(WidgetTester tester, String name) async {
  final folder = Platform.environment['FPAI_SPEECH_PROOF'];
  if (folder == null) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const Key('golden-root')));
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    await File('$folder/$name.png').writeAsBytes(data!.buffer.asUint8List());
  });
}

class _DelayedVoice extends _InstalledVoice {
  final pending = <Completer<void>>[];
  final owners = <bool Function()>[];
  @override
  Future<void> stop() async {}
  @override
  Future<void> previewZonosVoice(String? voiceKey, ZonosAccent? accent, {required String messageId, required bool Function() isOpen, bool expression = false}) {
    currentMessageId = messageId;
    owners.add(isOpen);
    pending.add(Completer<void>());
    return pending.last.future;
  }
}

void main() {
  testWidgets('stopping an old preview cannot release a newer one', (tester) async {
    final settings = TtsSettings()..load();
    await settings.setTtsEnabled(true);
    await settings.setTtsEngine('zonos3');
    await settings.setExpression(mode: 'automatic');
    final voice = _DelayedVoice();
    await pumpGolden(
      tester,
      ExpressiveSpeech(settings: settings, tts: voice),
      brightness: Brightness.dark,
      surface: const Size(720, 520),
    );
    for (final label in ['Hear example', 'Stop preview', 'Hear example']) {
      await tester.tap(find.text(label));
      await tester.pump();
    }
    voice.pending.first.complete();
    await tester.pump();
    expect(voice.owners.first(), isFalse);
    expect(voice.owners.last(), isTrue);
    expect(find.text('Stop preview'), findsOneWidget);
    voice.pending.last.complete();
    await tester.pump();
    expect(find.text('Hear example'), findsOneWidget);
  });

  for (final width in [1440, 1920]) {
    for (final brightness in Brightness.values) {
      testWidgets('expressive speech on $width ${brightness.name} reopens on saved mode and strength', (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        TtsSettings open() => TtsSettings()
          ..initializeBase(prefs, () {})
          ..load();
        final settings = open();
        await settings.setTtsEnabled(true);
        await settings.setTtsEngine('zonos3');
        final installed = _InstalledVoice();
        Future<void> show(TtsSettings value) => pumpGolden(
          tester,
          SizedBox(
            width: 720,
            child: ChangeNotifierProvider<TtsService>.value(
              value: installed,
              child: SingleChildScrollView(child: VoiceMediaTtsSection(value, key: ObjectKey(value))),
            ),
          ),
          brightness: brightness,
          theme: AppThemeId.midnight,
          surface: Size(width.toDouble(), 520),
        );
        await show(settings);
        expect(find.byType(Slider), findsNothing);
        Future<void> choose(String mode) async {
          await tester.tap(find.byType(DropdownButton<SpeechMode>));
          await tester.pumpAndSettle();
          await tester.tap(find.text(mode).last);
          await tester.pumpAndSettle();
        }

        await choose('Automatic');
        expect(find.textContaining('nearby narration'), findsOneWidget);
        await choose('Directed');
        final slider = find.byType(Slider);
        await tester.tapAt(tester.getCenter(slider));
        await tester.pumpAndSettle();
        expect(settings.expressionIntensity, 50);
        await show(open());
        expect(find.textContaining('Cues stay visible'), findsOneWidget);
        expect(find.text('50%'), findsOneWidget);
        expect(find.text('Enabled — Voice: Savannah'), findsOneWidget);
        expect(tester.getCenter(find.text('Configure')).dy, lessThan(tester.getCenter(find.text('Expressive speech')).dy));
        expect(tester.getCenter(find.text('Manage voices')).dy, greaterThan(tester.getCenter(find.text('Hear example')).dy));
        expect(find.text('Hear example'), findsOneWidget);
        await _capture(tester, 'desktop-$width-${brightness.name}');
        await tester.tap(find.text('Hear example'));
        await tester.pump();
        expect(find.text('Stop preview'), findsOneWidget);
        await tester.tap(find.text('Stop preview'));
        await tester.pumpAndSettle();
        expect(installed.example.isCompleted, isTrue);
        expect(find.text('Hear example'), findsOneWidget);
        final sliderFocus = find.descendant(of: slider, matching: find.byType(FocusableActionDetector));
        tester.widget<FocusableActionDetector>(sliderFocus).focusNode!.requestFocus();
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(open().expressionIntensity, 55);
        await choose('Off');
        expect(open().speechMode, SpeechMode.off);
        final plain = open();
        await plain.setTtsEngine('kokoro');
        await plain.setExpression(mode: 'automatic');
        await show(plain);
        expect(find.textContaining('skips cues'), findsOneWidget);
        expect(find.text('Hear example'), findsNothing);
        expect(find.byType(Slider), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('provider setup explains the expressive model on $width ${brightness.name}', (tester) async {
        final settings = TtsSettings()..load();
        await settings.setTtsEngine('openai');
        final fields = List.generate(3, (_) => TextEditingController());
        for (final field in fields) {
          addTearDown(field.dispose);
        }
        await pumpGolden(
          tester,
          SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: OpenAiTtsSettings(
                settings: settings,
                voices: const [],
                apiKeyController: fields.first,
                modelController: fields[1],
                baseUrlController: fields.last,
                obscureApiKey: true,
                onToggleObscure: () {},
              ),
            ),
          ),
          brightness: brightness,
          theme: AppThemeId.midnight,
          surface: Size(width.toDouble(), 600),
        );
        expect(find.textContaining('Only gpt-4o-mini-tts'), findsOneWidget);
        await tester.enterText(find.byType(TextField).at(1), 'gpt-4o-mini-tts');
        expect(settings.expressionEngine, 'gpt-4o-mini-tts');
        await _capture(tester, 'model-$width-${brightness.name}');
        expect(tester.takeException(), isNull);
      });
    }
  }
}
