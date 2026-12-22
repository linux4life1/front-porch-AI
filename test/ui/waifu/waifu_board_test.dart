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
}
