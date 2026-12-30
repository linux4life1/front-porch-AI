// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/settings/widgets/prompt_slot_card.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory sandbox;

  setUp(() async {
    sandbox = await Directory.systemTemp.createTemp('fpai_prompt_feedback_');
    SharedPreferences.setMockInitialValues({'update_auto_check': false});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => sandbox.path,
        );
  });
  tearDown(() async {
    await AppDatabase.closeAndReset();
    if (await sandbox.exists()) await sandbox.delete(recursive: true);
  });

  Future<StorageService> exerciseReset(
    WidgetTester tester,
    PromptSlot slot,
  ) async {
    final storage = (await tester.runAsync(() async {
      final value = StorageService();
      await value.initialized;
      await value.presetSettings.savePrompt('Custom', 'Original instructions.');
      await slot.writeText(value, 'Original instructions.');
      await slot.writeSavedName(value, 'Custom');
      return value;
    }))!;
    addTearDown(storage.dispose);
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final builtIn = slot.builtIns.first;
    await tester.pumpWidget(
      ChangeNotifierProvider<StorageService>.value(
        value: storage,
        child: MaterialApp(
          theme: AppTheme.build(brightness: Brightness.dark),
          home: Scaffold(
            body: SingleChildScrollView(
              child: PromptSlotCard(
                slot: slot,
                title: 'Prompt',
                helper: 'Instructions',
                fieldLabel: 'Prompt text',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    Future<void> reset() async {
      await tester.tap(find.text('Reset to built-in'));
      await tester.pumpAndSettle();
      if (slot.builtIns.length > 1) {
        await tester.tap(find.text(builtIn.label));
        await tester.pumpAndSettle();
      }
    }

    final confirmation = find.text('Reset to ${builtIn.label}.');
    await reset();
    expect(slot.shownText(storage), builtIn.text);
    expect(slot.savedName(storage), isNull);
    expect(confirmation, findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(slot.shownText(storage), 'Original instructions.');
    expect(slot.savedName(storage), 'Custom');

    await reset();
    expect(confirmation, findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Undo'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(confirmation, findsNothing, reason: 'the reset banner must expire');
    expect(find.text('Undo'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    return storage;
  }

  testWidgets('fallback reset Undo is usable and auto-dismisses', (
    tester,
  ) async {
    final slot = PromptSlot.oneToOne;
    final storage = await exerciseReset(tester, slot);
    expect(slot.shownText(storage), slot.builtIns.first.text);
    expect(slot.savedName(storage), isNull);
  });

  testWidgets('group reset Undo is usable and auto-dismisses', (tester) async {
    final slot = PromptSlot.group;
    final storage = await exerciseReset(tester, slot);
    expect(slot.shownText(storage), slot.builtIns.first.text);
    expect(slot.savedName(storage), isNull);
  });
}
