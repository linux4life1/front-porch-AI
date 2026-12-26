// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/services/waifu/waifu_review.dart';
import 'package:front_porch_ai/ui/waifu/waifu_page.dart';

void main() {
  final longLine = 'a' * 1500;
  final patch = WaifuPatch(
    'clock.py',
    '@@ -1 +1 @@\n-$longLine\n+replace this line\n',
    snapshot: true,
  );

  WaifuSession project(String root) {
    final session = WaifuSession(
      folderRoot: root,
      coworker: CharacterCard(name: 'Clover'),
    )..addMember(CharacterCard(name: 'Luna'));
    final task = session.addTask('Fix clock')..lane = WaifuLane.review;
    session.addTask('Unrelated card');
    session.transcript.addAll([
      WaifuMessage.user('${session.taskPrefix(task)}Fix clock'),
      const WaifuMessage.assistant('Clover updated the clock.'),
      const WaifuMessage.user('Unrelated discussion'),
      const WaifuMessage.assistant('No change here.'),
      WaifuMessage.user(session.reviewDraft(task)),
      const WaifuMessage.assistant('Luna reviewed the update.', speaker: 1),
    ]);
    task.turns.addAll([
      WaifuTaskTurn(
        start: 0,
        end: 2,
        speaker: 0,
        review: false,
        patches: [patch],
      ),
      const WaifuTaskTurn(start: 4, end: 6, speaker: 1, review: true),
    ]);
    return session;
  }

  test('task turns and full patches survive a project reload', () async {
    final root = await Directory.systemTemp.createTemp('waifu-review');
    addTearDown(() => root.delete(recursive: true));
    final session = project(root.path);
    final store = WaifuStore(root.path);
    await store.saveLast(session);
    final loaded = (await store.loadLast())!;
    final task = loaded.tasks.first;
    expect(task.turns.first.patches.single.text, patch.text);
    expect(loaded.taskMessages(task.turns.last).last.speaker, 1);
    expect(loaded.tasks.last.turns, isEmpty);
    expect(loaded.taskFor('Task #1 — edited draft'), task);
    expect(loaded.taskFor('Task #9 — edited draft'), isNull);
    expect(loaded.taskFor('A plain follow-up'), isNull);
    expect(loaded.taskFor(loaded.reviewDraft(task)), task);
  });

  testWidgets('Board history isolates work and review and opens a full patch', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1440, 900);
    addTearDown(t.view.reset);
    final session = project('project');
    await t.pumpWidget(
      MaterialApp(
        home: WaifuPage(
          session: session,
          harness: WaifuHarness(session: session),
        ),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(Finder target) async {
      await t.tap(target);
      await t.pumpAndSettle();
    }

    await tap(find.text('Board'));
    await tap(find.text('Task history'));
    expect(find.text('Luna reviewed the update.'), findsOneWidget);
    expect(find.text('Unrelated discussion'), findsNothing);
    await tap(find.text('2. Luna · Review'));
    await tap(find.text('1. Clover · Work').last);
    expect(find.text('Clover updated the clock.'), findsOneWidget);
    await tap(find.text('Changes'));
    await tap(find.text('clock.py'));
    expect(find.text('-$longLine'), findsOneWidget);
    expect(find.text('+replace this line'), findsOneWidget);
  });
}
