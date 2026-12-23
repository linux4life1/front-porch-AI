// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/waifu/waifu_page.dart';

void main() {
  testWidgets(
    'board handoff preserves edit attribution and never replaces a draft',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1440, 900);
      addTearDown(t.view.reset);
      final s = WaifuSession(
        folderRoot: 'project',
        coworker: CharacterCard(name: 'Clover'),
      );
      s.addMember(CharacterCard(name: 'Luna'));
      s.turnWrites.add(
        const WaifuWriteRecord(
          relativePath: 'README.md',
          before: 'a',
          after: 'b',
        ),
      );
      await t.pumpWidget(
        MaterialApp(
          home: WaifuPage(
            session: s,
            harness: WaifuHarness(session: s),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.text('Board'));
      await tap(find.text('Task'));
      await t.enterText(find.byType(TextFormField), 'Check docs');
      await t.pumpAndSettle();
      await tap(find.text('Save task'));
      expect(s.tasks.single.title, 'Check docs');
      await t.dragFrom(
        t.getCenter(find.text('Check docs')),
        const Offset(420, 0),
      );
      await t.pumpAndSettle();
      expect(s.tasks.single.lane, WaifuLane.review);
      await tap(find.widgetWithText(ChoiceChip, 'Luna'));
      expect(s.activeMember, 1);
      expect(find.text('Clover changed README.md'), findsOneWidget);
      await tap(find.byTooltip('Draft message to Clover'));
      expect(s.activeMember, 0);
      expect(find.text('Task #1 — Check docs'), findsOneWidget);
      await tap(find.text('Task'));
      await t.enterText(find.byType(TextFormField), 'Other task');
      await t.pumpAndSettle();
      await tap(find.text('Save task'));
      await tap(find.byTooltip('Draft message to Clover').first);
      expect(find.text('Task #1 — Check docs'), findsOneWidget);
      expect(s.transcript, isEmpty);
    },
  );

  testWidgets(
    'team and workspace flank the composer and fold together on resize',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1440, 900);
      addTearDown(t.view.reset);
      final session = WaifuSession(
        folderRoot: 'project',
        coworker: CharacterCard(name: 'Clover'),
      );
      await t.pumpWidget(
        MaterialApp(
          home: WaifuPage(
            session: session,
            harness: WaifuHarness(session: session),
          ),
        ),
      );
      await t.pumpAndSettle();
      final meter = find.byKey(const Key('waifu-meter'));
      expect(meter, findsOneWidget);
      expect(find.text('Context'), findsNothing);
      session
        ..tokensUsed = 250000
        ..tokensFromApi = true
        ..contextBudget = 1000000;
      await t.tap(meter);
      await t.pumpAndSettle();
      expect(find.text('250K / 1M'), findsOneWidget);
      await t.tap(meter);
      await t.pumpAndSettle();
      expect(find.text('25% context'), findsOneWidget);
      final team = find.text('Studio team');
      final workspace = find.text('Workspace');
      final composer = find.byKey(const Key('waifu-composer'));
      expect(t.getTopRight(team).dx, lessThan(t.getTopLeft(composer).dx));
      expect(
        t.getTopLeft(workspace).dx,
        greaterThan(t.getTopRight(composer).dx),
      );
      await t.enterText(composer, 'Check the links');
      await t.tap(find.byTooltip('Hide team'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('waifu-team-panel')), findsNothing);
      expect(workspace, findsOneWidget);
      t.view.physicalSize = const Size(1000, 800);
      await t.pumpAndSettle();
      expect(t.getCenter(team).dx, greaterThan(t.getTopRight(composer).dx));
      expect(find.text('Check the links'), findsOneWidget);
    },
  );
}
