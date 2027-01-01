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

// Plot-driven bogey staging (docs/design/boons-and-bogies.md §6, maintainer
// ruling 2026-11-28). The story says WHEN a flaw surfaces and the written
// reply says WHETHER it cost anything; nothing accrues per reply. These pin
// the staging math and the two parsers; `test/live/bogey_beat_live_test.dart`
// pins how a real model reads a scene.

import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/bogey_roll.dart';
import 'package:front_porch_ai/services/chat/growth_bogey_beat.dart';
import 'package:front_porch_ai/services/chat/growth_boons_bogies.dart';
import 'package:front_porch_ai/services/chat/realism_tools.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/facade/chat_tools/chat_tools_growth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../integration_test/support/fake_backend.dart';
import '../../helpers/chat_service_harness.dart';

void _mockPathProvider() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'getApplicationDocumentsDirectory') {
          return Directory.systemTemp.createTempSync('fpai_bogey_').path;
        }
        return null;
      });
}

/// The marker [GrowthService.bogeyNudgeFor] puts in a reply prompt.
const _nudge = '[SCENE NOTE';

GrowthRingData _ring({
  required String id,
  required String category,
  required String content,
  String? metadata,
  int advance = 0,
  int pressure = 0,
  int cooldown = 0,
}) => GrowthRingData(
  id: id,
  sessionId: 's1',
  characterId: 'mira',
  content: content,
  category: category,
  strength: 0.3,
  pinned: false,
  retired: false,
  createdAt: DateTime(2026),
  lastReinforcedAt: DateTime(2026),
  updatedAt: DateTime(2026),
  metadata: metadata,
  advanceCount: advance,
  bogeyPressure: pressure,
  bogeyCooldown: cooldown,
  bogeyDelivered: false,
  masterDeclined: false,
);

GrowthRingData _bogey(String id, {int pressure = 0, int cooldown = 0}) => _ring(
  id: id,
  category: BoonsBogies.kCategoryBogey,
  content: 'Loud footsteps',
  metadata: BoonsBogies.bogeyMetadata(),
  pressure: pressure,
  cooldown: cooldown,
);

void main() {
  group('staging: the story decides when a flaw surfaces', () {
    test('the invited flaw is staged, gets heat, and starts a cooldown', () {
      final s = BogeyRoll.stage(
        gauges: [(pressure: 0, cooldown: 0), (pressure: 40, cooldown: 0)],
        hooked: [true, false],
        stageable: [true, true],
        chancePercents: [100, 100],
        random: Random(1),
      );
      expect(s.staged, 0);
      expect(s.after[0].pressure, BogeyRoll.heatPerBeat);
      expect(
        s.after[0].cooldown,
        inInclusiveRange(BogeyRoll.cooldownMin, BogeyRoll.cooldownMax),
      );
      // The flaw nobody invited keeps its heat and is simply resting.
      expect(s.after[1].pressure, 40);
      expect(s.after[1].cooldown, 0);
    });

    test('nothing invited stages nothing, and every resting gauge ticks', () {
      final s = BogeyRoll.stage(
        gauges: [(pressure: 20, cooldown: 3), (pressure: 0, cooldown: 0)],
        hooked: [false, false],
        stageable: [true, true],
        chancePercents: [100, 100],
        random: Random(2),
      );
      expect(s.staged, isNull);
      expect(s.after[0].cooldown, 2);
      expect(s.after[1].cooldown, 0);
    });

    test('a flaw still resting cannot be staged, even when the scene invites '
        'it', () {
      final s = BogeyRoll.stage(
        gauges: [(pressure: 50, cooldown: 1)],
        hooked: [true],
        stageable: [true],
        chancePercents: [100],
        random: Random(3),
      );
      expect(s.staged, isNull);
      expect(s.after.single.cooldown, 0);
      expect(s.after.single.pressure, 50);
    });

    test('two invited flaws: the hotter one is staged, the other holds', () {
      final s = BogeyRoll.stage(
        gauges: [(pressure: 25, cooldown: 0), (pressure: 75, cooldown: 0)],
        hooked: [true, true],
        stageable: [true, true],
        chancePercents: [100, 100],
        random: Random(4),
      );
      expect(s.staged, 1);
      expect(s.after[1].pressure, BogeyRoll.pressureCap);
    });

    test('a linked boon that fully holds the flaw back keeps it off the page '
        'without spending its cooldown', () {
      final s = BogeyRoll.stage(
        gauges: [(pressure: 25, cooldown: 0)],
        hooked: [true],
        stageable: [true],
        chancePercents: [0],
        random: Random(5),
      );
      expect(s.staged, isNull);
      expect(s.after.single.pressure, 25);
    });

    test('heat stops at the cap', () {
      final s = BogeyRoll.stage(
        gauges: [(pressure: 90, cooldown: 0)],
        hooked: [true],
        stageable: [true],
        chancePercents: [100],
        random: Random(6),
      );
      expect(s.after.single.pressure, BogeyRoll.pressureCap);
    });

    test('a worn flaw waits for stakes; a live one never does', () {
      expect(BogeyRoll.mayStageWorn(quiet: false, highStakes: false), isTrue);
      expect(BogeyRoll.mayStageWorn(quiet: true, highStakes: false), isFalse);
      expect(BogeyRoll.mayStageWorn(quiet: true, highStakes: true), isTrue);
    });

    test('a long quiet stretch cannot manufacture an opening', () {
      final early = BogeyRoll.stage(
        gauges: [(pressure: 0, cooldown: 0)],
        hooked: [false],
        stageable: [true],
        chancePercents: [100],
        misses: [BogeyRoll.kDueMisses - 2],
        random: Random(1),
      );
      expect(early.staged, isNull);
      expect(early.misses.single, BogeyRoll.kDueMisses - 1);
      expect(early.after.single.pressure, 0);

      final due = BogeyRoll.stage(
        gauges: [(pressure: 0, cooldown: 0)],
        hooked: [false],
        stageable: [true],
        chancePercents: [100],
        misses: [BogeyRoll.kDueMisses - 1],
        random: Random(1),
      );
      expect(due.staged, isNull);
      expect(due.misses.single, BogeyRoll.kDueMisses);
      expect(due.after.single, (pressure: 0, cooldown: 0));
    });

    test(
      'a boon that fully holds a flaw keeps it off the page when it is due',
      () {
        final s = BogeyRoll.stage(
          gauges: [(pressure: 0, cooldown: 0)],
          hooked: [false],
          stageable: [true],
          chancePercents: [0],
          misses: [100],
          random: Random(1),
        );
        expect(s.staged, isNull);
        expect(s.misses.single, 100);
      },
    );
  });

  group('the reply decides whether it cost anything', () {
    test('a falter steps the ladder and stops one below Master', () {
      expect(BogeyRoll.advanceForOutcome(0, outcome: BogeyOutcome.faltered), 1);
      expect(
        BogeyRoll.advanceForOutcome(10, outcome: BogeyOutcome.faltered),
        11,
      );
      expect(
        BogeyRoll.advanceForOutcome(11, outcome: BogeyOutcome.faltered),
        11,
      );
    });

    test('a met moment wears the flaw down, two steps under a Master boon', () {
      expect(BogeyRoll.advanceForOutcome(6, outcome: BogeyOutcome.held), 5);
      expect(
        BogeyRoll.advanceForOutcome(
          6,
          outcome: BogeyOutcome.held,
          holdSteps: 2,
        ),
        4,
      );
      expect(BogeyRoll.advanceForOutcome(0, outcome: BogeyOutcome.held), 0);
    });

    test('the meter falls only when the flaw is met', () {
      expect(BogeyRoll.pressureForOutcome(75, BogeyOutcome.held), 0);
      expect(BogeyRoll.pressureForOutcome(75, BogeyOutcome.faltered), 75);
    });

    test('Master needs a run of faltering, not a count of visits', () {
      expect(BogeyRoll.kMasterFalterRun, greaterThanOrEqualTo(2));
    });
  });

  group('the beat the reply is asked to carry', () {
    test(
      'depth changes the cost and a linked strength survives a terse read',
      () {
        final flaw = _bogey('b1');
        String cue(int count) => BogeyRoll.injectionText(
          flaw.copyWith(advanceCount: count),
          'Kage',
          boon: 'Moves without a sound',
        );
        expect({cue(0), cue(4), cue(12)}, hasLength(3));
        expect(cue(4), contains('Moves without a sound'));
        expect(cue(12), isNot(contains('play it small')));
      },
    );

    test('native calls must report both the opening and the prior outcome', () {
      final tool = kBogeyBeatEvalTools.single['function'] as Map;
      final required = (tool['parameters'] as Map)['required'];
      expect(required, contains('why'));
      expect(required, contains('beat'));
    });

    test('names the flaw and the situation, and leaves the outcome open', () {
      final line = BogeyRoll.injectionText(
        _bogey('b1'),
        'Kage',
        hook: 'the narrow bridge over the moat',
      );
      expect(line, contains('Loud footsteps'));
      expect(line, contains('the narrow bridge over the moat'));
      expect(line, contains('falter or may meet it'));
    });

    test('without a reason it still stages the flaw', () {
      final line = BogeyRoll.injectionText(_bogey('b1'), 'Kage');
      expect(line, contains('Loud footsteps'));
      expect(line, contains('Kage'));
    });

    test('a linked boon is offered as the thing that holds', () {
      final line = BogeyRoll.injectionText(
        _bogey('b1'),
        'Kage',
        hook: 'loose flagstones',
        boon: 'Moves without a sound',
      );
      expect(line, contains('Moves without a sound'));
    });
  });

  group('the judge answer parsers', () {
    test('a hook is read as a number or a quoted number', () {
      expect(BogeyBeat.parseHook('{"hook": 2}'), 2);
      expect(BogeyBeat.parseHook('{"hook": "2"}'), 2);
      expect(BogeyBeat.parseHook('{"hook":"none"}'), isNull);
      expect(BogeyBeat.parseHook('{"hook": 0}'), isNull);
      expect(BogeyBeat.parseHook('{}'), isNull);
      expect(BogeyBeat.parseHook('not json'), isNull);
    });

    test('the situation is read, and "none" means no reason', () {
      expect(
        BogeyBeat.parseSituation('{"why":"the narrow ledge above the moat"}'),
        'the narrow ledge above the moat',
      );
      expect(BogeyBeat.parseSituation('{"why":"none"}'), isEmpty);
      expect(BogeyBeat.parseSituation('{"why":""}'), isEmpty);
      expect(BogeyBeat.parseSituation('{}'), isEmpty);
    });

    test(
      'an outcome is only faltered or held; anything else holds the tally',
      () {
        expect(
          BogeyBeat.parseOutcome('{"beat":"faltered"}'),
          BogeyOutcome.faltered,
        );
        expect(BogeyBeat.parseOutcome('{"beat":"held"}'), BogeyOutcome.held);
        expect(BogeyBeat.parseOutcome('{"beat":"none"}'), isNull);
        expect(
          BogeyBeat.parseOutcome('{"beat":"a flagstone clatters underfoot"}'),
          isNull,
        );
        expect(BogeyBeat.parseOutcome('{}'), isNull);
      },
    );
  });

  test(
    'the prompt numbers the roster and asks for the tool on the tools arm',
    () {
      final textArm = BogeyBeat.prompt(
        charName: 'Kage',
        flaws: ['Loud footsteps', 'Cannot lie to authority'],
        recent: 'User: we cross the bridge.',
      );
      expect(textArm, contains('1. Loud footsteps'));
      expect(textArm, contains('2. Cannot lie to authority'));
      expect(textArm, contains('ONLY valid JSON'));
      expect(textArm, contains('A compliment invites'));
      expect(textArm, isNot(contains('{"hook": "none"')));

      final toolsArm = BogeyBeat.prompt(
        charName: 'Kage',
        flaws: ['Loud footsteps'],
        recent: 'User: we cross the bridge.',
        toolsMode: true,
      );
      expect(toolsArm, contains(kBogeyBeatToolName));
      expect(toolsArm, contains('ONLY the tool'));
    },
  );

  group('bogey staging in a real turn (fake backend, Realism on)', () {
    late AppDatabase db;
    late StorageService storage;
    late ChatService chat;
    late FakeBackendServer backend;
    late CharacterCard card;

    setUpAll(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      _mockPathProvider();
    });

    setUp(() async {
      HttpOverrides.global = null;
      SharedPreferences.setMockInitialValues({
        'update_auto_check': false,
        'realism_default': true,
      });
      db = AppDatabase.forTesting();
      backend = await FakeBackendServer.start(
        replyPieces: ['She leans on the porch rail.'],
      );
      storage = StorageService();
      chat = buildTestChatService(
        db,
        storage,
        repository: CharacterRepository(db, storage),
        llm: OpenRouterService(
          apiUrl: '${backend.baseUrl}/v1',
          modelName: 'smoke-model',
        ),
      );
      await storage.initialized;
      await storage.memorySettings.setCharacterEvolutionEnabled(true);
      await storage.memorySettings.setBoonsBogiesEnabled(true);
      await storage.realismSettings.setOneShotMode(OneShotMode.off);
      card = CharacterCard(
        name: 'Bogey Tester',
        description: 'Exists only inside the bogey turn test.',
        firstMessage: 'Welcome to the porch.',
        frontPorchExtensions: FrontPorchExtensions(
          realismEnabled: true,
          needsSimEnabled: false,
          chaosModeEnabled: false,
          traitKit: [
            TraitKitEntry(
              kind: TraitKitEntry.kindBogey,
              text: 'Knocks things over when nervous',
            ),
          ],
        ),
      )..dbId = 'char-bogey-turn';
    });

    tearDown(() async {
      chat.dispose();
      await backend.close();
      await db.close();
    });

    Future<void> settle() async {
      for (
        var i = 0;
        i < 400 && (chat.isGenerating || chat.isSettlingTurn);
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    Future<GrowthRingData> bogey() async {
      final rings = await db.getGrowthRings(
        chat.currentSessionId!,
        chat.characterIdFor(card),
      );
      return rings.singleWhere((r) => r.category == 'bogey');
    }

    /// One send, and the reply prompt it produced (the judge and the other
    /// evals are filtered out).
    Future<String> send(String text) async {
      final mark = backend.chatBodies.length;
      await chat.sendMessage(text);
      await settle();
      final replies = backend.chatBodies
          .skip(mark)
          .where((b) => !b.contains('respond with ONLY'))
          .where((b) => !b.contains('You are tracking the flaws of'))
          .toList();
      expect(replies, hasLength(1), reason: 'one reply prompt per send');
      return replies.single;
    }

    test('a staged beat rides one reply, its verdict steps the ladder once, '
        'and no beat repeats back to back', () async {
      await chat.setActiveCharacter(card);
      await settle();
      final start = (await bogey()).advanceCount;
      var beats = 0;
      var nudgedLast = false;
      for (var i = 0; i < 30; i++) {
        final nudged = (await send('Turn $i on the porch.')).contains(_nudge);
        if (nudged) {
          // Two in a row is a parked beat that never cleared, or staging
          // that ignored the cooldown it just started.
          expect(nudgedLast, isFalse, reason: 'reply $i repeated the beat');
          beats++;
        }
        nudgedLast = nudged;
      }
      expect(beats, greaterThan(0), reason: '30 replies with no beat');
      // The verdict for the last beat lands on a turn that may not exist.
      final delta = (await bogey()).advanceCount - start;
      expect(delta, inInclusiveRange(beats - 1, beats));
    }, timeout: const Timeout(Duration(minutes: 4)));

    test('Bogey chips follow delivered replies across save and reload', () async {
      await chat.setActiveCharacter(card);
      await settle();
      final positions = <int>[];
      for (var i = 0; i < 12 && positions.length < 2; i++) {
        if ((await send('Turn $i on the porch.')).contains(_nudge)) {
          positions.add(chat.messages.length - 1);
        }
      }
      expect(positions, hasLength(2));
      final owner = chat.characterIdFor(card);
      Object? chips() => bbRingsJson(chat, owner, allowed: true)
          .singleWhere((r) => r['category'] == 'bogey')['receipts'];
      expect(chips(), positions);
      await chat.reloadCurrentSession();
      await settle();
      expect(chips(), positions);
      await chat.continueGeneration();
      await settle();
      expect(chips(), positions);
      await storage.memorySettings.setBogeyRollsEnabled(false);
      await chat.regenerateLastMessage();
      await settle();
      expect(chips(), [positions.first]);
      await chat.selectSwipe(positions.last, 0);
      await settle();
      expect(chips(), positions);
      final originalId = (await bogey()).id;
      await chat.forkFromMessage(positions.last);
      await settle();
      expect((await bogey()).id, isNot(originalId));
      expect(chips(), positions);
      await chat.deleteMessage(positions.first);
      await settle();
      expect(chips(), [positions.last - 1]);
      // A firing must never turn into a dependency of the seeded trait.
      expect((await bogey()).sourceMessageIds, isNull);
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('a scene that invites nothing stages nothing', () async {
      await chat.setActiveCharacter(card);
      await settle();
      final before = await bogey();
      for (var i = 0; i < 8; i++) {
        final reply = await send('NOFLAW quiet porch, turn $i.');
        expect(reply, isNot(contains(_nudge)));
      }
      final after = await bogey();
      expect(after.advanceCount, before.advanceCount);
      expect(after.bogeyPressure, before.bogeyPressure);
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('Porch Life "Bogey rolls" off: the judge is never called', () async {
      await storage.memorySettings.setBogeyRollsEnabled(false);
      await chat.setActiveCharacter(card);
      await settle();
      final calls = backend.bogeyBeatRequests;
      for (var i = 0; i < 4; i++) {
        expect(await send('Turn $i, rolls off.'), isNot(contains(_nudge)));
      }
      expect(backend.bogeyBeatRequests, calls);
    }, timeout: const Timeout(Duration(minutes: 2)));
  });
}
