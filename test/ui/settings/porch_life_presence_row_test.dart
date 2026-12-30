// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Phase 4: the Group presence context preference lives in Porch Life ->
// Memory & Heart, directly after The Journal and its nested controls. The
// switch reads and writes the persisted memory setting and the compatibility
// note stays visible while the switch is off.

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/settings/tabs/porch_life_memory_group.dart';
import 'package:front_porch_ai/ui/settings/widgets/feature_row.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

import '../../golden/support/creator_test_support.dart';

void main() {
  setupPathProviderMock();

  testWidgets('Group presence context row sits after The Journal and '
      'persists its switch', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService();
    addTearDown(storage.dispose);
    storage.memorySettings.initializeBase(prefs, storage.notifyListeners);

    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ChangeNotifierProvider<StorageService>.value(
        value: storage,
        child: MaterialApp(
          theme: AppTheme.build(brightness: Brightness.light),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Consumer<StorageService>(
                builder: (_, s, _) => PorchLifeMemoryGroup(
                  storage: s,
                  expandDetailsSignal: (version: 0, expanded: true),
                  forceExpandVersion: 0,
                  highlightedId: null,
                  rowKeyFor: (id) => ValueKey(id),
                  onJumpTo: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));

    final label = find.text('Group presence context');
    expect(label, findsOneWidget);
    expect(find.text('Self-care while away'), findsNothing);
    expect(find.textContaining('members you mark Away can rest'), findsOneWidget);
    expect(
      find.text('Limit what group members know about scenes they missed.'),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'Older or imported scenes with unknown attendance stay readable',
      ),
      findsOneWidget,
      reason: 'compatibility note is visible with the switch off',
    );
    final journalY = tester.getTopLeft(find.text('Promises')).dy;
    final presenceY = tester.getTopLeft(label).dy;
    final pocketsY = tester.getTopLeft(find.text('Pockets & Wardrobe')).dy;
    expect(journalY, lessThan(presenceY));
    expect(presenceY, lessThan(pocketsY));

    final row = find.ancestor(of: label, matching: find.byType(FeatureRow));
    final switchFinder = find.descendant(
      of: row,
      matching: find.byType(Switch),
    );
    expect(tester.widget<Switch>(switchFinder).value, isFalse);
    expect(storage.memorySettings.groupPresenceContextEnabled, isFalse);

    await tester.tap(switchFinder);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    expect(storage.memorySettings.groupPresenceContextEnabled, isTrue);
    expect(tester.widget<Switch>(switchFinder).value, isTrue);
    expect(prefs.getBool('group_presence_context_enabled'), isTrue);
  });

  testWidgets('a stored-on preference opens with the switch on and turns '
      'off when tapped', (tester) async {
    SharedPreferences.setMockInitialValues({
      'group_presence_context_enabled': true,
    });
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService();
    addTearDown(storage.dispose);
    storage.memorySettings.initializeBase(prefs, storage.notifyListeners);
    storage.memorySettings.load();

    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ChangeNotifierProvider<StorageService>.value(
        value: storage,
        child: MaterialApp(
          theme: AppTheme.build(brightness: Brightness.light),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Consumer<StorageService>(
                builder: (_, s, _) => PorchLifeMemoryGroup(
                  storage: s,
                  expandDetailsSignal: (version: 0, expanded: true),
                  forceExpandVersion: 0,
                  highlightedId: null,
                  rowKeyFor: (id) => ValueKey(id),
                  onJumpTo: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));

    final label = find.text('Group presence context');
    final row = find.ancestor(of: label, matching: find.byType(FeatureRow));
    final switchFinder = find.descendant(
      of: row,
      matching: find.byType(Switch),
    );
    expect(storage.memorySettings.groupPresenceContextEnabled, isTrue);
    expect(tester.widget<Switch>(switchFinder).value, isTrue);

    await tester.tap(switchFinder);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    expect(storage.memorySettings.groupPresenceContextEnabled, isFalse);
    expect(tester.widget<Switch>(switchFinder).value, isFalse);
    expect(prefs.getBool('group_presence_context_enabled'), isFalse);
  });
}
