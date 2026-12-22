// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Front Porch AI is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';

void main() {
  test('switching speaker invalidates the managed agent persona and stamps tool activity', () {
    final s = WaifuSession(
      folderRoot: 'project',
      coworker: CharacterCard(name: 'Clover'),
    );
    final h = WaifuHarness(
      session: s,
      backend: const OpenCodePorchBackend(
        baseUrl: 'local',
        apiKey: '',
        modelId: 'model',
      ),
    );
    s.addMember(CharacterCard(name: 'Luna'));
    expect(h.seat.needsReseat, isFalse);
    s.selectMember(1);
    expect(h.seat.needsReseat, isTrue);
    h.onTool(name: 'read', detail: 'README.md', ok: true);
    expect(
      s.transcript.singleWhere((m) => m.kind == WaifuMsgKind.assistant).speaker,
      1,
    );
  });
  test(
    'project roster, ownership and speakers survive switching and reopening',
    () async {
      final root = await Directory.systemTemp.createTemp('waifu-team');
      addTearDown(() => root.delete(recursive: true));
      final store = WaifuStore(root.path);
      final s = WaifuSession(
        folderRoot: root.path,
        coworker: CharacterCard(name: 'Clover'),
      );
      s.transcript.add(const WaifuMessage.assistant('Earlier'));
      s.addMember(CharacterCard(name: 'Luna'));
      s.selectMember(1);
      final task = s.addTask('Check saves');
      task.lane = WaifuLane.review;
      s.transcript.add(
        WaifuMessage.assistant(
          '',
          speaker: s.activeMember,
        ).copyWith(text: 'Later'),
      );
      s.todos.write([
        {'content': 'engine step'},
      ]);
      await store.saveLast(s);
      final loaded = (await store.loadLast())!;
      expect(loaded.coworker.name, 'Luna');
      loaded.selectMember(0);
      expect(loaded.transcript.map((m) => loaded.member(m.speaker).name), [
        'Clover',
        'Luna',
      ]);
      expect(loaded.tasks.single.lane, WaifuLane.review);
      expect(loaded.member(loaded.tasks.single.owner).name, 'Luna');
      expect(loaded.todos.items.single.content, 'engine step');
      loaded.running = true;
      loaded.selectMember(1);
      expect(loaded.coworker.name, 'Clover');
    },
  );
}
