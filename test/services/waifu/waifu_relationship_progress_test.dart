// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/services/waifu/waifu_banter.dart';

void main() {
  WaifuSession workshop(String root) =>
      WaifuSession(
          folderRoot: root,
          coworker: CharacterCard(name: 'Clover'),
        )
        ..addMember(CharacterCard(name: 'Luna'))
        ..addMember(CharacterCard(name: 'Violet'))
        ..dynamics.set(0, 1, bond: 0, rival: true);

  const review = [
    WaifuMessage.assistant('The boundary needs coverage.', speaker: 1),
  ];

  test(
    'only completed reviewed tasks earn credit, once per card across reload',
    () async {
      final root = await Directory.systemTemp.createTemp('waifu-progress');
      addTearDown(() => root.delete(recursive: true));
      final store = WaifuStore(root.path);
      final s = workshop(root.path);
      final task = s.addTask('Fix clock')..lane = WaifuLane.review;
      s.recordReview(
        task,
        owner: 0,
        reviewer: 1,
        replies: [...review, const WaifuMessage.stage('Stopped')],
      );
      expect(task.reviewer, isNull);
      s.recordReview(
        task,
        owner: 0,
        reviewer: 1,
        replies: [
          ...review,
          const WaifuMessage.tool(name: 'read', output: 'Denied', ok: false),
        ],
      );
      expect(task.reviewer, isNull);
      s.recordReview(task, owner: 0, reviewer: 1, replies: review);
      expect(s.dynamics.respect(0, 1), 0);
      await store.saveLast(s);

      final loaded = (await store.loadLast())!;
      final savedTask = loaded.tasks.single;
      expect(savedTask.reviewer, 1);
      loaded.moveTask(savedTask, WaifuLane.done);
      expect(loaded.feelings.feelings.first.score, 5);
      expect(loaded.dynamics.respect(0, 1), 2);
      expect(loaded.dynamics.respect(1, 0), 1);
      expect(loaded.dynamics.memories(1, 0).single.text, 'Fix clock');
      await store.saveLast(loaded);

      final resumed = (await store.loadLast())!;
      final same = resumed.tasks.single;
      resumed.moveTask(same, WaifuLane.review);
      resumed.recordReview(same, owner: 0, reviewer: 1, replies: review);
      resumed.moveTask(same, WaifuLane.done);
      expect(resumed.dynamics.respect(0, 1), 2);
      expect(resumed.dynamics.memories(1, 0), hasLength(1));

      final reassigned = resumed.addTask('New owner')..lane = WaifuLane.review;
      resumed.recordReview(reassigned, owner: 0, reviewer: 1, replies: review);
      resumed.moveTask(reassigned, WaifuLane.done, owner: 2);
      expect(resumed.dynamics.respect(0, 1), 2);
    },
  );

  test('rivalry grows independently and stays off for the other character', () {
    final s = workshop('clock');
    for (var i = 1; i <= 4; i++) {
      final task = s.addTask('Review $i')..lane = WaifuLane.review;
      s.recordReview(task, owner: 0, reviewer: 1, replies: review);
      s.moveTask(task, WaifuLane.done);
      expect(s.dynamics.rivalry(0, 1), 1 + i ~/ 2);
      expect(s.dynamics.rivalry(1, 0), 0);
    }
    expect(s.feelings.feelings.first.score, 20);
    expect(s.dynamics.respect(0, 1), 8);
    expect(
      s.dynamics.socialContext(0, 1, callbacks: false),
      contains('rematch'),
    );
    s.dynamics.set(0, 1, bond: 20, rival: false);
    expect(s.dynamics.rivalry(0, 1), 0);
    s.dynamics.set(0, 1, bond: 20, rival: true);
    expect(s.dynamics.rivalry(0, 1), 1);
    expect(s.dynamics.respect(0, 1), 8);
  });

  test(
    'pinned asides stay with their pair and can be recalled or forgotten',
    () {
      final s = workshop('clock');
      const line = WaifuMessage(
        kind: WaifuMsgKind.banter,
        text: 'Moonbeam, I owe you a cinnamon bun.',
        detail: '1',
      );
      expect(s.rememberAside(line), true);
      expect(s.rememberAside(line), false);
      expect(s.dynamics.memories(0, 2), isEmpty);
      expect(s.dynamics.memories(1, 0).single.joke, true);
      s.interaction = WaifuInteraction.chatty;
      s.selectMember(1);
      s.transcript.addAll([
        const WaifuMessage.assistant('Clock fixed.'),
        const WaifuMessage.user('Check it'),
        ...review,
      ]);
      expect(waifuBanterPrompt(s)?.prompt, contains('cinnamon bun'));
      s.dynamics.forget(s.dynamics.memories(0, 1).single);
      expect(waifuBanterPrompt(s)?.prompt, isNot(contains('cinnamon bun')));
    },
  );
}
