// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Clock mutators (nudge / set clock / set start date) must gate on Passage
// of Time — the only story-clock driver — not Realism, Needs, or the
// leftover standalone pref.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/story_clock.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/facade/chat_tools_facade.dart';
import 'package:front_porch_ai/ui/chat_components/sidebar/character_state/time_strip.dart';

import '../../golden/support/fakes.dart';
import '../../helpers/chat_db_teardown.dart';
import '../../helpers/chat_service_harness.dart';

void _setupPathProviderMock() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'getApplicationDocumentsDirectory') {
          return Directory.systemTemp.createTempSync('fpai_clocknudge_').path;
        }
        return null;
      });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _setupPathProviderMock();

  test('StoryClock.isRunning keys off Passage of Time only', () {
    expect(StoryClock.isRunning(passageOfTimeEnabled: true), isTrue);
    expect(StoryClock.isRunning(passageOfTimeEnabled: false), isFalse);
  });

  group('ChatService nudge', () {
    late AppDatabase db;
    late StorageService storage;
    late ChatService chat;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'update_auto_check': false,
        'realism_default': false,
        'passage_of_time_default': true,
      });
      db = AppDatabase.forTesting();
      storage = StorageService();
      chat = buildTestChatService(db, storage, repository: CharacterRepository(db, storage));
      await storage.initialized;
      final card = CharacterCard(
        name: 'Nia',
        firstMessage: 'Hey.',
        frontPorchExtensions: FrontPorchExtensions(realismEnabled: false),
      )..dbId = 'char-clock-1';
      await chat.setActiveCharacter(card);
      await chat.setRealismEnabled(false);
      await chat.setNeedsSimEnabled(false);
    });

    tearDown(() => disposeChatThenCloseDb(chat, db));

    test('Realism off + Needs off + PoT on → nudge succeeds', () async {
      expect(chat.timeService.passageOfTimeEnabled, isTrue);
      final before = chat.timeService.clock;
      await chat.nudgeTimePeriod(1);
      expect(
        chat.timeService.clock.isAfter(before),
        isTrue,
        reason: 'PoT alone must be enough for the chevrons to work',
      );
    });

    test('PoT off → nudge is a no-op', () async {
      await chat.setPassageOfTimeEnabled(false);
      final before = chat.timeService.clock;
      await chat.nudgeTimePeriod(1);
      expect(chat.timeService.clock, before);
    });
  });

  testWidgets('PoT on → TimeStrip chevrons are present', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    addTearDown(storage.dispose);

    final chat = FakeChatService(realismEnabled: false, needsSimEnabled: false);
    addTearDown(chat.dispose);
    expect(chat.timeService.passageOfTimeEnabled, isTrue);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<StorageService>.value(value: storage),
          ChangeNotifierProvider<ChatService>.value(value: chat),
        ],
        child: MaterialApp(
          home: Scaffold(body: TimeStrip(chat: chat)),
        ),
      ),
    );
    await tester.pump();
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    expect(find.byIcon(Icons.chevron_left), findsOneWidget);
  });

  testWidgets('Porch Life off → TimeStrip chevrons are hidden', (tester) async {
    SharedPreferences.setMockInitialValues({'passage_of_time_default': false});
    final storage = StorageService();
    addTearDown(storage.dispose);
    await storage.realismSettings.setPassageOfTimeDefault(false);

    final chat = FakeChatService(realismEnabled: false, needsSimEnabled: false);
    addTearDown(chat.dispose);
    // Chevrons follow Porch Life live — leftover per-chat is not a gate.

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<StorageService>.value(value: storage),
          ChangeNotifierProvider<ChatService>.value(value: chat),
        ],
        child: MaterialApp(
          home: Scaffold(body: TimeStrip(chat: chat)),
        ),
      ),
    );
    await tester.pump();
    expect(find.byIcon(Icons.chevron_right), findsNothing);
  });

  testWidgets('TimeStrip nudges lead the line and hold position as the label widens', (tester) async {
    // Issue 848: the period label changes width as time advances ("Morning" →
    // "Late Morning"), so nudges that trail it slide under the cursor between
    // taps. The chevrons must sit before the label and not move with it.
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    addTearDown(storage.dispose);

    Future<Offset> forwardNudgeFor(String timeOfDay) async {
      final chat = FakeChatService(realismEnabled: false, needsSimEnabled: false, timeOfDay: timeOfDay);
      addTearDown(chat.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<StorageService>.value(value: storage),
            ChangeNotifierProvider<ChatService>.value(value: chat),
          ],
          child: MaterialApp(
            home: Scaffold(body: SizedBox(width: 260, child: TimeStrip(chat: chat))),
          ),
        ),
      );
      await tester.pump();
      return tester.getTopLeft(find.byIcon(Icons.chevron_right));
    }

    final morning = await forwardNudgeFor('morning');
    final lateMorning = await forwardNudgeFor('late_morning');

    expect(lateMorning.dx, morning.dx, reason: 'the forward nudge must not move when the period label widens (#848)');
    expect(morning.dx, lessThan(tester.getTopLeft(find.text('Late Morning')).dx), reason: 'the nudge leads the label it can no longer displace');
  });

  test('web tools snapshot: PoT alone is a moving clock', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    addTearDown(storage.dispose);
    await storage.initialized;
    await storage.realismSettings.setStandaloneClockEnabled(false);
    final fake = FakeChatService(realismEnabled: false, needsSimEnabled: false);
    addTearDown(fake.dispose);
    final facade = ChatToolsFacade(fake, storage, null);
    final time = facade.state()['time'] as Map;
    expect(
      time['clockRunning'],
      isTrue,
      reason: 'PoT on is a moving clock with Realism and Needs off',
    );
  });

  test('web tools snapshot: Porch Life off is a paused clock', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    addTearDown(storage.dispose);
    await storage.initialized;
    await storage.realismSettings.setPassageOfTimeDefault(false);
    final fake = FakeChatService(realismEnabled: true, needsSimEnabled: true);
    addTearDown(fake.dispose);
    final facade = ChatToolsFacade(fake, storage, null);
    final time = facade.state()['time'] as Map;
    expect(time['clockRunning'], isFalse);
  });
}
