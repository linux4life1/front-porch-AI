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

  test('the work ledger tells the speaking member who wrote what', () {
    final s = WaifuSession(
      folderRoot: 'project',
      coworker: CharacterCard(name: 'Vera'),
    );
    s.addMember(CharacterCard(name: 'Pip'));
    s.transcript.addAll([
      WaifuMessage.user('look around'),
      WaifuMessage.assistant('', speaker: 0),
      WaifuMessage.tool(name: 'read', output: 'lib/a.dart', ok: true),
      WaifuMessage.user('fix the meatballs'),
      WaifuMessage.assistant('', speaker: 1),
      WaifuMessage.tool(name: 'edit', output: 'lib/src/produce.dart', ok: true),
      WaifuMessage.tool(name: 'bash', output: 'dart test', ok: true),
    ]);
    final ledger = waifuWorkLedger(s);
    expect(
      ledger,
      contains('Pip: edited lib/src/produce.dart; ran "dart test"'),
    );
    expect(ledger, contains('Vera (you): none of your own in this repo yet'));
    expect(waifuTurnVoice(s), contains('Work ledger'));
  });

  test('a solo member gets no ledger noise', () {
    final s = WaifuSession(
      folderRoot: 'project',
      coworker: CharacterCard(name: 'Vera'),
    );
    s.transcript.addAll([
      WaifuMessage.user('fix'),
      WaifuMessage.assistant('', speaker: 0),
      WaifuMessage.tool(name: 'edit', output: 'lib/a.dart', ok: true),
    ]);
    expect(waifuWorkLedger(s), isEmpty);
    expect(waifuTurnVoice(s), isNot(contains('Work ledger')));
  });

  group('teammate model references', () {
    test('a remote pick survives encode, store and restore as itself', () {
      final choice = WaifuMemberModel.remote(
        'https://nano-gpt.com/api/v1',
        'deepseek-v3',
      );
      expect(choice.encode(), startsWith(kRemotePrefix));
      expect(WaifuMemberModel.decode(choice.encode()), choice);
      // Legacy saves stored a bare local path; it must still decode as local.
      expect(
        WaifuMemberModel.decode('models/one.gguf'),
        const WaifuMemberModel.local('models/one.gguf'),
      );
      expect(WaifuMemberModel.decode(null).kind, WaifuMemberModelKind.shared);
      expect(const WaifuMemberModel.shared().encode(), isNull);
    });

    test(
      'a remote teammate choice round-trips through the session store',
      () async {
        final root = await Directory.systemTemp.createTemp('waifu-model');
        addTearDown(() => root.delete(recursive: true));
        final store = WaifuStore(root.path);
        final s = WaifuSession(
          folderRoot: root.path,
          coworker: CharacterCard(name: 'Vera'),
        );
        s.addMember(CharacterCard(name: 'Pip'));
        const remote = WaifuMemberModel.remote(
          'https://nano-gpt.com/api/v1',
          'deepseek-v3',
        );
        s.configure(1, StudioRole.reviewer, remote.encode());
        await store.saveLast(s);
        final loaded = (await store.loadLast())!;
        expect(loaded.modelChoice(1), remote);
        expect(
          loaded.teamSettings.map((row) => row['model']),
          contains(remote.encode()),
        );
      },
    );

    test('the provider plan dedupes backends and skips keyless ones', () {
      final plan = buildWaifuTeamProviderPlan(
        sharedProviderId: 'porch',
        choices: const {
          0: '${kRemotePrefix}https://nano-gpt.com/api/v1|deepseek-v3',
          1: '${kRemotePrefix}https://nano-gpt.com/api/v1|qwen3-coder',
          2: '${kRemotePrefix}https://no-key.example/v1|m1',
        },
        keyFor: (url) => url.contains('nano-gpt') ? 'nk' : '',
        nameFor: waifuBackendLabelFor,
      );
      expect(plan.providers, hasLength(1));
      expect(plan.providers.single.baseUrl, 'https://nano-gpt.com/api/v1');
      expect(plan.providers.single.models, ['deepseek-v3', 'qwen3-coder']);
      expect(plan.providers.single.id, 'porch_team0');
    });

    test(
      'resolving an unconfigured backend gives guidance, not a silent fallback',
      () {
        final plan = buildWaifuTeamProviderPlan(
          sharedProviderId: 'porch',
          choices: const {},
          keyFor: (_) => '',
          nameFor: waifuBackendLabelFor,
        );
        expect(
          () => plan.resolve(
            const WaifuMemberModel.remote('https://gone.example/v1', 'm'),
            'shared-slot',
          ),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('gone.example'),
            ),
          ),
        );
        // Shared and local picks always ride the shared provider.
        expect(
          plan
              .resolve(const WaifuMemberModel.shared(), 'shared-slot')
              .providerId,
          'porch',
        );
        expect(
          plan
              .resolve(
                const WaifuMemberModel.local('models/one.gguf'),
                'shared-slot',
              )
              .modelId,
          'shared-slot',
        );
      },
    );

    test('the seat routes shared and local picks to the porch provider', () {
      final s = WaifuSession(
        folderRoot: 'project',
        coworker: CharacterCard(name: 'Vera'),
      );
      final h = WaifuHarness(
        session: s,
        backend: const OpenCodePorchBackend(
          baseUrl: 'local',
          apiKey: '',
          modelId: 'model',
        ),
      );
      expect(h.seat.turnModel.providerId, 'porch');
      s.configure(0, StudioRole.general, 'models/one.gguf');
      expect(h.seat.turnModel.providerId, 'porch');
      expect(h.seat.turnModel.modelId, 'model');
    });

    test(
      'a remote pick without a configured backend fails the turn loudly',
      () {
        final s = WaifuSession(
          folderRoot: 'project',
          coworker: CharacterCard(name: 'Vera'),
        );
        final h = WaifuHarness(
          session: s,
          backend: const OpenCodePorchBackend(
            baseUrl: 'local',
            apiKey: '',
            modelId: 'model',
          ),
        );
        s.configure(
          0,
          StudioRole.general,
          const WaifuMemberModel.remote(
            'https://nano-gpt.com/api/v1',
            'deepseek-v3',
          ).encode(),
        );
        expect(
          () => h.seat.turnModel,
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('nano-gpt'),
            ),
          ),
        );
        // Clearing the pick routes the teammate back to the shared backend;
        // the loud failure leaves no half-wired seat behind.
        s.configure(0, StudioRole.general, null);
        expect(h.seat.turnModel.providerId, 'porch');
      },
    );

    test(
      'changing a teammate model re-sits the seat so the config is rewritten',
      () {
        final s = WaifuSession(
          folderRoot: 'project',
          coworker: CharacterCard(name: 'Vera'),
        );
        final h = WaifuHarness(
          session: s,
          backend: const OpenCodePorchBackend(
            baseUrl: 'local',
            apiKey: '',
            modelId: 'model',
          ),
        );
        expect(h.seat.needsReseat, isFalse);
        s.configure(
          0,
          StudioRole.general,
          const WaifuMemberModel.remote(
            'https://nano-gpt.com/api/v1',
            'deepseek-v3',
          ).encode(),
        );
        expect(h.seat.needsReseat, isTrue);
      },
    );
  });
}
