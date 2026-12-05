// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Slice 7 guards (design §3 "Minted places"): the clock judge's
// scene_place field gains one more legal value, "new", carried with a
// NAME and a one-line DESCRIPTOR (the same pair cast detection uses).
// It fires only when the reply narrates arriving at a NAMED place that
// is not in the reachable list; an unnamed side street never
// qualifies; nothing mints until a human taps. The evaluator only
// flags — same law as slice 6's moves.

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/services/chat/scene_mint_state.dart';
import 'package:front_porch_ai/services/chat/time_service.dart';

TimeService makeService({
  List<({String id, String label})>? Function()? getScenePlaceOffer, void Function(String id)? onScenePlace, void Function(String name, String descriptor)? onNewPlace,
}) => TimeService(
  onNotify: () {}, onSaveChat: () async {}, onSetPendingRealismMetadata: (_, _) {}, onPatchLastMessageRealismState: (_, _, _) {}, getScenePlaceOffer: getScenePlaceOffer, onScenePlace: onScenePlace,
  onNewPlace: onNewPlace,
);

Future<String> runTurn(TimeService t, String reply) async {
  String? prompt;
  await t.evaluateTimeProgressAndPostureIfNeeded(
    charName: 'Nia', recent: 'User: hi\nNia: hello', shortTermTierName: 'Warm', onChunk: null, fireLLMEval: (p, {onChunk}) async {
      prompt = p;
      return reply;
    }, stripThinkBlocks: (s) => s, extractJsonBool: (text, key) {
      final m = RegExp('"$key"\\s*:\\s*(true|false)').firstMatch(text);
      return m == null ? null : m.group(1) == 'true';
    }, setSpatialStance: (_) {}, getCurrentSpatialStance: () => 'on the porch', getCharacterEmotion: () => 'content', getEmotionIntensity: () => 'mild', timeOnly: true,
  );
  return prompt ?? '';
}

void main() {
  const offer = [(id: 'p-tea', label: 'Tea Rooms')];

  group('the new value mints nothing but a flag', () {
    test('a NAMED new place flags the pair; no name, or a blank one, flags '
        'nothing', () async {
      String? name, desc;
      var fired = false;
      final t = makeService(
        getScenePlaceOffer: () => offer, onNewPlace: (n, d) {
          name = n;
          desc = d;
          fired = true;
        },
      );
      await runTurn(
        t, '{"minutes_elapsed": 10, "scene_place": "new", ' '"new_place_name": "The Salt Garden", ' '"new_place_descriptor": "hedged beds beside the tideline"}',
      );
      expect(name, 'The Salt Garden');
      expect(desc, 'hedged beds beside the tideline');

      // Cleared so the two refusals below cannot pass on the pair this turn
      // already fired.
      name = null;
      desc = null;
      fired = false;

      await runTurn(t, '{"minutes_elapsed": 10, "scene_place": "new"}');
      expect(fired, isFalse, reason: 'unnamed side streets never qualify');

      await runTurn(
        t, '{"scene_place": "new", "new_place_name": "  ", ' '"new_place_descriptor": "x"}',
      );
      expect(fired, isFalse);
    });

    test('the prompt names "new" among the legal answers, and a switch-off '
        'prompt stays byte-quiet about new places', () async {
      final t = makeService(
        getScenePlaceOffer: () => offer, onNewPlace: (_, _) {},
      );
      final withOffer = await runTurn(t, '{"minutes_elapsed": 5}');
      expect(withOffer, contains('"new"'));
      expect(withOffer, contains('named'));

      final off = makeService(
        getScenePlaceOffer: () => null, onNewPlace: (_, _) => throw StateError('must not fire'),
      );
      final withoutOffer = await runTurn(off, '{"minutes_elapsed": 5}');
      expect(withoutOffer, isNot(contains('new_place_name')));
      expect(withoutOffer, isNot(contains('"new"')));
    });
  });

  group('ignored mint names', () {
    test('an ignored name is never re-flagged for this chat, and a session '
        'reset forgets the ignore list', () {
      final m = SceneMintState();
      m.ignore('The Salt Garden');
      expect(
        m.isIgnored('the salt garden'), isTrue, reason: 'case-insensitive',
      );
      expect(m.isIgnored('Gate House'), isFalse);
      m.reset();
      expect(m.isIgnored('The Salt Garden'), isFalse);
      expect(m.pending, isNull);
    });
  });
}
