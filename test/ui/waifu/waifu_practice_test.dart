// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/waifu/waifu_practice.dart';

import 'package:front_porch_ai/ui/waifu/waifu_home_view.dart';

class _Checkpoint extends WaifuStore {
  _Checkpoint() : super('unused');
  int step = 10;
  @override
  Future<int> practiceStep() async => step;
  @override
  Future<void> savePracticeStep(int next) async {
    step = next;
  }
}

void main() {
  testWidgets(
    'home resumes the original review checkpoint and restarts without a sit-down',
    (t) async {
      final store = _Checkpoint();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WaifuHomeView(projects: const [], store: store),
          ),
        ),
      );
      await t.tap(find.text('Take the tour'));
      await t.pumpAndSettle();
      expect(find.text('Move to review'), findsOneWidget);
      await t.tap(find.byTooltip('Restart tour'));
      await t.pumpAndSettle();
      expect(store.step, 0);
      expect(find.textContaining('Meet your team'), findsOneWidget);
    },
  );

  testWidgets(
    'offline rehearsal streams scripted tools and completes without a harness',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1024, 720);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: WaifuHomeView(projects: [])),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(String label) async {
        final button = find.text(label);
        await t.ensureVisible(button);
        await t.tap(button);
        await t.pumpAndSettle();
      }

      await tap('Take the tour');
      expect(find.byType(WaifuPractice), findsOneWidget);
      await tap('Next');
      await tap('Next');
      await t.tap(find.byKey(const Key('waifu-meter')));
      await t.pumpAndSettle();
      expect(find.text('2048 / 8192'), findsOneWidget);
      await tap('Board');
      await tap('Task');
      await tap('Save task');
      await tap('Draft message to Clover');
      await tap('Yolo');
      expect(find.text('Choose Build for this repair.'), findsOneWidget);
      await tap('Build');
      expect(find.text('Task #1 — Hide empty minutes'), findsOneWidget);
      await t.tap(find.text('Send'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('waifu-tool-pending-0')), findsOneWidget);
      await t.pumpAndSettle();
      await tap('Allow once');
      expect(find.byKey(const Key('waifu-work-strip')), findsOneWidget);
      await tap('Undo');
      expect(find.byKey(const Key('waifu-work-strip')), findsNothing);
      await tap('Redo');
      expect(find.textContaining('2 passed'), findsNothing);
      expect(
        waifuGrantFor('bash', [
          t.widget<Text>(find.text('pytest test_duration.py')).data!,
        ]),
        (label: 'pytest test_duration.py', project: true),
      );
      await tap('Deny');
      expect(find.textContaining('Denied. Nothing ran.'), findsOneWidget);
      expect(find.textContaining('2 passed'), findsNothing);
      await tap('Remember for project');
      expect(find.textContaining('2 passed'), findsOneWidget);
      await tap('Move to review');
      await tap('Draft review');
      await tap('Ask Luna to review');
      expect(find.textContaining('Review task #1 by Clover'), findsOneWidget);
      expect(find.text('Mark done'), findsNothing);
      await tap('Send');
      expect(find.text('Luna'), findsOneWidget);
      await tap('Mark done');
      await tap('Save lesson');
      await tap('Finish');
      expect(find.byType(WaifuPractice), findsNothing);
      expect(find.byKey(const Key('waifu-sit-down')), findsOneWidget);
    },
  );
  test(
    'checkpoint never becomes a workspace or modifies the project index',
    () async {
      final dir = await Directory.systemTemp.createTemp('practice-');
      addTearDown(() => dir.delete(recursive: true));
      final store = WaifuStore(dir.path);
      expect(await store.practiceStep(), 0);
      await store.savePracticeStep(7);
      expect(await WaifuStore(dir.path).practiceStep(), 7);
      expect(await store.listProjects(), isEmpty);
      expect(await store.loadLast(), isNull);
      await store.savePracticeStep(0);
      expect(await store.practiceStep(), 0);
    },
  );
}
