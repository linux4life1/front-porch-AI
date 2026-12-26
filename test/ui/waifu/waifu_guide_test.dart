// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/waifu/waifu_page.dart';

import 'package:front_porch_ai/ui/chat_components/chat_components.dart';
import 'package:front_porch_ai/ui/waifu/waifu_tool_log.dart';
import 'package:front_porch_ai/ui/waifu/waifu_transcript.dart';

void main() {
  testWidgets(
    'guided actions, commands and memory work without model traffic',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1440, 900);
      addTearDown(t.view.reset);
      final s = WaifuSession(
        folderRoot: 'demo',
        coworker: CharacterCard(name: 'Clover'),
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

      Future<void> command(String text) async {
        await t.enterText(find.byKey(const Key('waifu-composer')), text);
        await t.pump();
        await tap(find.byKey(const Key('waifu-send')));
      }

      await tap(find.text('Take the tour'));
      await tap(find.text('Next'));
      await tap(find.text('Next'));
      await tap(find.byKey(const Key('waifu-meter')));
      expect(find.textContaining('Hand off a task'), findsOneWidget);
      await tap(find.text('Board'));
      expect(find.textContaining('Review the work'), findsOneWidget);
      await tap(find.byTooltip('Exit tour'));
      s.approvals.remember(waifuGrantFor('bash', ['dart test'])!);
      await command('/approvals');
      expect(find.text('dart test'), findsOneWidget);
      await tap(find.text('Revoke'));
      expect(s.approvals.allowed, isEmpty);
      expect(find.text('No saved approvals.'), findsOneWidget);
      await tap(find.text('Close'));
      await command('/plan');
      expect(s.mode, WaifuMode.plan);
      await command('/remember Keep durations compact');
      await tap(find.text('Save lesson'));
      expect(s.lessons.single.note, 'Keep durations compact');
      await command('/memory');
      await tap(find.byKey(const Key('waifu-auto-learn')));
      expect(s.autoLearn, isTrue);
      await tap(find.byTooltip('Remove lesson'));
      await tap(find.text('Remove'));
      expect(s.lessons, isEmpty);
      await tap(find.text('Close'));
      await command('/typo');
      expect(s.transcript, isEmpty);
    },
  );

  testWidgets(
    'a tool-only turn keeps its log without an empty speaker bubble',
    (t) async {
      final s = WaifuSession(
        folderRoot: 'project',
        coworker: CharacterCard(name: 'Clover'),
      );
      s.transcript.addAll(const [
        WaifuMessage.user('Check the import'),
        WaifuMessage.assistant(
          '  ',
          chips: [WaifuToolChip(name: 'read', detail: 'a.dart', ok: true)],
        ),
        WaifuMessage.stage('No reply'),
      ]);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WaifuTranscript(session: s, coworker: 'Clover'),
          ),
        ),
      );
      expect(
        t.widget<ChatMessageList>(find.byType(ChatMessageList)).messages,
        hasLength(1),
      );
      expect(find.byType(WaifuToolLog), findsOneWidget);
      expect(find.text('No reply'), findsOneWidget);
    },
  );
}
