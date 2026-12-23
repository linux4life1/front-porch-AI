// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/waifu/waifu_page.dart';

void main() {
  WaifuSession team(String root) =>
      WaifuSession(
          folderRoot: root,
          coworker: CharacterCard(name: 'Clover'),
        )
        ..addMember(CharacterCard(name: 'Luna'))
        ..addMember(CharacterCard(name: 'Violet'));

  test('project bonds are directional and survive renaming and reopening with Lite members excluded', () async {
    final root = await Directory.systemTemp.createTemp('studio-bond');
    addTearDown(() => root.delete(recursive: true));
    final store = WaifuStore(root.path);
    final s = team(root.path);
    s.addMember(
      CharacterCard(
        name: 'Fern',
        frontPorchExtensions: FrontPorchExtensions(tier: 'lite'),
      ),
    );
    s.dynamics.set(1, 0, bond: 120, rival: true);
    s.coworker = CharacterCard(name: 'Clover Green');
    await store.saveLast(s);
    final other = team('${root.path}/other');
    await store.saveLast(other);
    expect((await store.loadLast())!.dynamics.competes(1, 0), false);
    final saved = (await store.loadSession(root.path))!;
    expect(saved.feelings.feelings.first.score, 0);
    expect(saved.dynamics.competes(0, 1), false);
    saved.selectMember(1);
    expect(saved.feelings.feelings.map((f) => f.name), [
      'Clover Green',
      'Violet',
    ]);
    expect(saved.feelings.feelings.first.tierName, 'Close');
    expect(saved.dynamics.competes(1, 0), true);
    saved.addMember(CharacterCard(name: 'River'));
    saved.addMember(CharacterCard(name: 'Sunny'));
    expect(saved.feelings.tracked, false);
  });

  test('only the active handoff gets a cue, with review owner taking priority over last speaker', () {
    final s = team('project');
    final task = s.addTask('Check clock')..lane = WaifuLane.review;
    s.selectMember(1);
    s.transcript.add(const WaifuMessage.assistant('Question', speaker: 2));
    s.dynamics.set(1, 0, bond: 120, rival: true);
    expect(waifuTurnVoice(s), isNot(contains('playful rivalry')));
    s.transcript.add(WaifuMessage.user('${s.reviewPrefix(task)}Check clock'));
    expect(waifuTurnVoice(s), contains('close friends'));
    expect(waifuTurnVoice(s), contains('playful rivalry'));
    expect(s.reviewDraft(task), isNot(contains('one playful line')));
    s.interaction = WaifuInteraction.chatty;
    expect(s.reviewDraft(task), contains('one playful line'));
    s.interaction = WaifuInteraction.focus;
    expect(s.reviewDraft(task), isNot(contains('one playful line')));
    expect(waifuTurnVoice(s), isNot(contains('Clover')));
    s.interaction = WaifuInteraction.chatty;
    s.transcript
      ..add(const WaifuMessage.assistant('Checked', speaker: 1))
      ..add(const WaifuMessage.user('Continue'));
    expect(waifuTurnVoice(s), isNot(contains('Clover')));
    s.transcript
      ..add(const WaifuMessage.assistant('Updated'))
      ..add(const WaifuMessage.user('Thoughts?'));
    expect(waifuTurnVoice(s), contains('playful rivalry'));
    s.dynamics.set(1, 0, bond: 0, rival: false);
    expect(waifuTurnVoice(s), isNot(contains('Clover')));
  });

  testWidgets(
    'edit the reviewer perspective and draft without dispatch, reassignment or lost text',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1440, 900);
      addTearDown(t.view.reset);
      final s = team('project');
      s.addTask('Clock').lane = WaifuLane.review;
      s.selectMember(1);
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
        final f = find.text(label).first;
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap('Team dynamics');
      await tap('Friendship: Neutral');
      await tap('Close');
      await tap('Playful rivalry');
      expect(s.dynamics.competes(1, 0), true);
      expect(s.feelings.feelings.first.tierName, 'Close');
      await tap('Board');
      await tap('Draft review');
      expect(find.text('Ask Clover to review'), findsNothing);
      await tap('Ask Violet to review');
      expect(s.activeMember, 2);
      await tap('Draft review');
      await tap('Ask Luna to review');
      expect(s.activeMember, 2);
      expect(s.tasks.single.owner, 0);
      expect(find.textContaining('Review task #1 by Clover'), findsOneWidget);
      expect(s.transcript, isEmpty);
    },
  );
}
