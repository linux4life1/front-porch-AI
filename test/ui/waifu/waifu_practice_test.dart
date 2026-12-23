// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/waifu/waifu_practice.dart';

void main() {
  testWidgets(
    'offline rehearsal streams scripted tools and completes without a harness',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1024, 720);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  ctx,
                  MaterialPageRoute<void>(
                    builder: (_) => const WaifuPractice(),
                  ),
                ),
                child: const Text('Practice'),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(String label) async {
        final button = find.text(label);
        await t.ensureVisible(button);
        await t.tap(button);
        await t.pumpAndSettle();
      }

      await tap('Practice');
      await tap('Next');
      await tap('Next');
      await t.tap(find.byKey(const Key('waifu-meter')));
      await t.pumpAndSettle();
      expect(find.text('2048 / 8192'), findsOneWidget);
      await tap('Board');
      await t.tap(find.text('Assign to Clover'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('waifu-tool-pending-0')), findsOneWidget);
      await t.pumpAndSettle();
      await tap('Yolo');
      expect(find.text('Choose Build for this repair.'), findsOneWidget);
      await tap('Build');
      await tap('Send');
      await tap('Allow once');
      expect(find.byKey(const Key('waifu-work-strip')), findsOneWidget);
      await tap('Undo');
      expect(find.byKey(const Key('waifu-work-strip')), findsNothing);
      await tap('Redo');
      expect(find.textContaining('2 passed'), findsOneWidget);
      await tap('Request review from Luna');
      expect(find.text('Luna'), findsOneWidget);
      await tap('Mark done');
      await tap('Save practice lesson');
      await tap('Finish');
      expect(find.byType(WaifuPractice), findsNothing);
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
