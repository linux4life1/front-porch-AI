// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/services/waifu/waifu_banter.dart';

void main() {
  WaifuSession workshop(String root) =>
      WaifuSession(
          folderRoot: root,
          coworker: CharacterCard(
            name: 'Clover',
            personality: 'An airship mechanic.',
          ),
        )
        ..addMember(CharacterCard(name: 'Luna'))
        ..interaction = WaifuInteraction.chatty
        ..selectMember(1)
        ..dynamics.set(0, 1, bond: 120, rival: true)
        ..transcript.addAll([
          const WaifuMessage.assistant('I updated the clock.'),
          const WaifuMessage.user('Review the formatter.'),
          const WaifuMessage.assistant(
            'The integer case produces 2h 1s.',
            speaker: 1,
          ),
        ]);

  test(
    'a handoff can cue the other character, with their card and relationship',
    () {
      final s = workshop('clock');
      final prompt = waifuBanterPrompt(s)!;
      expect(prompt.speaker, 0);
      expect(prompt.prompt, contains('airship mechanic'));
      expect(prompt.prompt, contains('playful rivalry'));
      expect(prompt.prompt, contains('2h 1s'));
      expect(prompt.prompt, isNot(contains('Review the formatter.')));
      s.interaction = WaifuInteraction.pair;
      expect(waifuBanterPrompt(s), isNull);
      s.interaction = WaifuInteraction.chatty;
      s.transcript.add(const WaifuMessage.stage('Stopped'));
      expect(waifuBanterPrompt(s), isNull);
    },
  );

  test('banter fires on a conversational turn with no file edits', () {
    final s =
        WaifuSession(
            folderRoot: 'chat',
            coworker: CharacterCard(name: 'Clover'),
          )
          ..addMember(CharacterCard(name: 'Luna'))
          ..interaction = WaifuInteraction.chatty
          ..selectMember(1)
          ..dynamics.set(0, 1, bond: 40, rival: false)
          ..transcript.addAll([
            const WaifuMessage.user('How did the migration go?'),
            const WaifuMessage.assistant('Cleanly, no conflicts.', speaker: 1),
          ]);
    // No turnWrites and no prior different-speaker turn: the old gate refused
    // banter here. A conversational reply is enough now.
    expect(s.turnWrites, isEmpty);
    final prompt = waifuBanterPrompt(s);
    expect(prompt, isNotNull);
    expect(prompt!.peer, 1);
    expect(prompt.speaker, isNot(1));
  });

  test('asides persist without changing speaker routing, and cannot prompt another aside', () async {
    final root = await Directory.systemTemp.createTemp('waifu-banter');
    addTearDown(() => root.delete(recursive: true));
    final s = workshop(root.path);
    s.transcript.add(
      const WaifuMessage(
        kind: WaifuMsgKind.banter,
        text: 'Luna, that clock is cleared for takeoff.',
      ),
    );
    final store = WaifuStore(root.path);
    await store.saveLast(s);
    final reopened = (await store.loadLast())!;
    expect(reopened.transcript.last.kind, WaifuMsgKind.banter);
    expect(reopened.handoffFrom, 1);
    expect(reopened.activeMember, 1);
    expect(waifuBanterPrompt(reopened), isNull);
    reopened.turnWrites.add(
      const WaifuWriteRecord(relativePath: 'clock', before: 'a', after: 'b'),
    );
    for (int i = 1; i <= 3; i++) {
      reopened.transcript.addAll([
        const WaifuMessage.user('Another change'),
        const WaifuMessage.assistant('Clock updated.', speaker: 1),
      ]);
      expect(waifuBanterPrompt(reopened) != null, i == 3);
    }
  });

  testWidgets(
    'starting another task cancels the idle timer before it can call the model',
    (tester) async {
      final session = workshop('clock');
      final model = _UnexpectedRequest();
      final banter = WaifuBanter();
      expect(
        banter.schedule(
          session,
          model,
          idle: () => true,
          save: () async {},
          changed: () {},
          finished: () {},
        ),
        isTrue,
      );
      await tester.pump(const Duration(seconds: 1));
      banter.cancel();
      await tester.pump(const Duration(seconds: 2));
      expect(model.calls, 0);
      expect(
        session.transcript.any((m) => m.kind == WaifuMsgKind.banter),
        isFalse,
      );
    },
  );

  test('accepts dialogue and rejects structured or multiline output', () {
    expect(
      parseWaifuBanter('“Luna, the clock is cleared for takeoff.”'),
      'Luna, the clock is cleared for takeoff.',
    );
    expect(parseWaifuBanter('One line\nAnother line'), isNull);
    expect(parseWaifuBanter('{"tool":"edit"}'), isNull);
  });
}

class _UnexpectedRequest extends LLMService {
  int calls = 0;
  @override
  String get backendName => 'test';
  @override
  bool get isReady => true;
  @override
  Stream<String> generateStream(GenerationParams params) {
    calls++;
    throw StateError('Cancellation should prevent the request');
  }
}
