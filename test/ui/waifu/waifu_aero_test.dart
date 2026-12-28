// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:front_porch_ai/ui/waifu/waifu_tool_log.dart';

import 'package:window_manager/legacy.dart';
import 'package:flame/game.dart';
import 'package:front_porch_ai/ui/waifu/waifu_aero.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/waifu/waifu_page.dart';

void main() {
  testWidgets(
    'successful tool calls fold together while failures stay visible',
    (t) async {
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: WaifuToolLog(
              chips: [
                WaifuToolChip(name: 'read', detail: 'one.dart', ok: true),
                WaifuToolChip(name: 'read', detail: 'two.dart', ok: true),
                WaifuToolChip(name: 'test', detail: 'failed check', ok: false),
              ],
            ),
          ),
        ),
      );
      expect(find.text('failed check'), findsOneWidget);
      expect(find.text('one.dart'), findsNothing);
      await t.tap(find.text('2 completed calls'));
      await t.pumpAndSettle();
      expect(find.text('two.dart'), findsOneWidget);
    },
  );

  test('atmosphere preferences survive reopening a project', () async {
    final root = await Directory.systemTemp.createTemp('studio-');
    addTearDown(() => root.delete(recursive: true));
    final store = WaifuStore(root.path);
    final s = WaifuSession(
      folderRoot: root.path,
      coworker: CharacterCard(name: 'Violet'),
    );
    expect(s.glassBlur, 20);
    expect(s.twilight, false);
    s
      ..glassBlur = 13
      ..glassOpacity = .65
      ..rain = false
      ..twilight = true;
    await store.saveLast(s);
    final loaded = (await store.loadLast())!;
    expect(
      (loaded.glassBlur, loaded.glassOpacity, loaded.rain, loaded.twilight),
      (13.0, .65, false, true),
    );
  });
  testWidgets(
    'focused studio mounts Flame rain and respects generation and reduced motion',
    (t) async {
      final s = WaifuSession(
        folderRoot: 'project',
        coworker: CharacterCard(name: 'Clover'),
      );
      Future<void> draw({bool reduced = false}) async {
        await t.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: StudioSky(session: s),
            ),
          ),
        );
        await t.pump();
        await t.pump(const Duration(milliseconds: 60));
      }

      final rain = find.byWidgetPredicate((w) => w is GameWidget);
      await draw();
      final listener = t.state(find.byType(StudioSky)) as WindowListener;
      listener.onWindowFocus();
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));
      expect(rain, findsOneWidget);
      listener.onWindowBlur();
      await t.pump();
      expect(rain, findsNothing);
      listener.onWindowFocus();
      await t.pump(const Duration(milliseconds: 60));
      s.running = true;
      await draw();
      expect(rain, findsNothing);
      s.running = false;
      await draw(reduced: true);
      expect(rain, findsNothing);
      s.rain = false;
      await draw();
      expect(rain, findsNothing);
    },
  );
  testWidgets('atmosphere and board selection preserve the project and draft', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1440, 900);
    addTearDown(t.view.reset);
    final s = WaifuSession(
      folderRoot: 'project',
      coworker: CharacterCard(name: 'Clover'),
    );
    s.addTask('Check links');
    final task = s.addTask('Check login');
    await t.pumpWidget(
      MaterialApp(
        home: WaifuPage(
          session: s,
          harness: WaifuHarness(session: s),
        ),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      await t.tap(find.text(label).first);
      await t.pumpAndSettle();
    }

    await t.enterText(find.byKey(const Key('waifu-composer')), 'Review first');
    await tap('Board');
    await tap('Check login');
    await tap('Start task');
    expect(task.lane, WaifuLane.active);
    await tap('Atmosphere');
    await tap('Twilight');
    await tap('Apply');
    expect(s.twilight, isTrue);
    expect(find.text('Review first'), findsOneWidget);
    expect(s.transcript, isEmpty);
  });
}
