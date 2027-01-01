// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/kobold/kobold_keeper_budget.dart';
import 'package:front_porch_ai/services/kobold/kobold_slot_api.dart';
import 'package:front_porch_ai/services/kobold/kobold_slot_keeper.dart';

class _Slots implements KoboldSlotApi {
  final state = List<int>.filled(5, 0);
  final loads = <int>[];
  int live = 0;
  int next = 100;
  @override
  Future<KoboldSlotCheck> check() async => KoboldSlotCheck(ok: true, slotTokens: List.of(state));
  @override
  Future<KoboldSlotLoad> load(int slot) async {
    loads.add(slot);
    live = state[slot];
    return KoboldSlotLoad(ok: live > 0, tokens: live);
  }

  @override
  Future<KoboldSlotSave> save(int slot) async {
    state[slot] = ++next;
    return KoboldSlotSave(ok: true, tokens: next, bytes: next * 1024);
  }

  @override
  Future<bool> clear() async {
    state.fillRange(0, state.length, 0);
    return true;
  }
}

void main() {
  test('two slots keep one dedicated actor and one shared perspective warm', () async {
    final api = _Slots();
    final keeper = KoboldSlotKeeper(
      api: api,
      loadGeneration: () => 1,
      plan: () async => const KoboldKeeperPlan.keep(2),
      recent: () => 0,
      underSwapLock: <T>(work) => work(),
      log: (_) {},
    );
    for (final actor in ['a', null, null, 'a', null]) {
      await keeper.chatStart('g', actor: actor, actorCount: 3);
      await keeper.chatEnd('g', actor: actor, ok: true);
      keeper.helperStart();
    }
    expect(keeper.kept, 2);
    expect(api.loads, [1, 0, 1]);
  });
  for (final capacity in [1, 2, 3]) {
    test('active cast stays within $capacity slots and forget removes the entire group', () async {
      final api = _Slots();
      final keeper = KoboldSlotKeeper(
        api: api,
        loadGeneration: () => 1,
        plan: () async => KoboldKeeperPlan.keep(capacity),
        recent: () => 0,
        underSwapLock: <T>(work) => work(),
        log: (_) {},
      );
      Future<void> turn(String actor) async {
        await keeper.chatStart('group', actor: actor, actorCount: 3);
        await keeper.chatEnd('group', actor: actor, ok: true);
        keeper.helperStart();
      }

      await turn('a');
      await turn('b');
      expect(keeper.kept, capacity.clamp(1, 2));
      await turn('a');
      expect(api.loads.length, capacity >= 2 ? 1 : 0);
      await turn('c');
      expect(keeper.kept, capacity);
      final before = api.loads.length;
      await turn('a');
      expect(api.loads.length - before, capacity >= 2 ? 1 : 0);
      expect(api.state.where((s) => s > 0).length, capacity);
      keeper.forget('group');
      await keeper.settle();
      expect(keeper.kept, 0);
      expect(api.state.every((s) => s == 0), isTrue);
    });
  }
}
