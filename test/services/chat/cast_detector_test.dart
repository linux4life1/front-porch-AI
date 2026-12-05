// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Tests for CastDetector (Scene Guests Phase 2 — recurring named side-character
// detection leaf). The detector is pure orchestration over injected closures,
// so the whole surface is unit-coverable: strict-JSON parse (incl. fenced /
// prose-wrapped / {"name": null}), the host/user/existing-guest/already-offered
// filters, the proper-name plausibility check, and null-on-empty (the KoboldCPP
// empty-eval gotcha). It must NEVER fire a second LLM-firing path — it only uses
// the injected fireLLMEval/stripThinkBlocks delegates.

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/services/chat/cast_detector.dart';

void main() {
  group('CastDetector', () {
    late List<String> primaryTexts;
    late List<String> guestNames;
    late Set<String> offeredOrIgnored;
    String? eval; // canned LLM reply (null = empty/backend down)
    int fireCount = 0;

    CastDetector build({String host = 'Aria', String user = 'You'}) {
      return CastDetector(
        getRecentPrimaryTexts: () => primaryTexts, fireLLMEval: (prompt) async {
          fireCount++;
          return eval;
        }, stripThinkBlocks: (t) => t
            .replaceAll(RegExp(r'<think>.*?</think>', dotAll: true), '') .trim(),
        getHostName: () => host, getUserName: () => user, getSceneGuestNames: () => guestNames, getOfferedOrIgnoredNames: () => offeredOrIgnored,
      );
    }

    setUp(() {
      primaryTexts = ['Aria waved as her sister Mara stepped onto the porch.'];
      guestNames = [];
      offeredOrIgnored = {};
      eval = '{"name": "Mara", "descriptor": "Aria\'s younger sister"}';
      fireCount = 0;
    });

    test('parses a valid candidate, and a fenced, prose-wrapped, think-block '
        'or descriptor-less eval too', () async {
      final r = await build().detect();
      expect(r, isNotNull);
      expect(r!.name, 'Mara');
      expect(r.descriptor, "Aria's younger sister");
      expect(fireCount, 1);

      eval =
          'Sure!\n```json\n{"name": "Mara", "descriptor": "the sister"}\n```\nDone.';
      final fenced = await build().detect();
      expect(fenced?.name, 'Mara');
      expect(fenced?.descriptor, 'the sister');

      eval =
          '<think>let me look</think>{"name": "Mara", "descriptor": "sister"}';
      expect((await build().detect())?.name, 'Mara');

      eval = '{"name": "Greaves"}';
      final bare = await build().detect();
      expect(bare?.name, 'Greaves');
      expect(bare?.descriptor, '');
    });

    test('null with nothing to read: no narration, an empty / backend-down '
        'eval (the KoboldCPP gotcha), {"name": null}, unparseable prose, and ' 'an implausible letterless name', () async {
      primaryTexts = ['   ', ''];
      final r = await build().detect();
      expect(r, isNull);
      expect(fireCount, 0, reason: 'must not fire the eval with no input');

      primaryTexts = ['Aria waved as her sister Mara stepped onto the porch.'];
      eval = null;
      expect(await build().detect(), isNull);
      eval = '';
      expect(await build().detect(), isNull);
      eval = '   ';
      expect(await build().detect(), isNull);
      eval = '{"name": null}';
      expect(await build().detect(), isNull);
      eval = 'There is no recurring character here.';
      expect(await build().detect(), isNull);
      eval = '{"name": "123", "descriptor": "x"}';
      expect(await build().detect(), isNull);
      eval = '{"name": "   ", "descriptor": "x"}';
      expect(await build().detect(), isNull);
    });

    test('rejects a candidate that is already someone: the host (collision '
        'either direction), the user, an existing scene guest and an ' 'already offered/ignored name', () async {
      eval = '{"name": "Aria", "descriptor": "the host"}';
      expect(await build().detect(), isNull);
      // First-name collision with a fuller host name.
      eval = '{"name": "Aria Vance", "descriptor": "x"}';
      expect(await build(host: 'Aria').detect(), isNull);
      eval = '{"name": "Sam", "descriptor": "the user"}';
      expect(await build(user: 'Sam').detect(), isNull);
      guestNames = ['mara'];
      eval = '{"name": "Mara", "descriptor": "the sister"}';
      expect(await build().detect(), isNull);
      guestNames = [];
      offeredOrIgnored = {'mara'};
      expect(await build().detect(), isNull);
    });

    // ── Balanced-JSON extraction (was a greedy \{.*\} that died on prose) ──────
    test('takes the FIRST balanced object: trailing prose with braces, and '
        'two objects emitted', () async {
      eval =
          '{"name": "Mara", "descriptor": "the sister"} ' 'Note: I picked her because {context} mentioned her twice.';
      final r = await build().detect();
      expect(r?.name, 'Mara');
      expect(r?.descriptor, 'the sister');

      eval = '{"name": "Mara", "descriptor": "a"}\n{"name": "Bram"}';
      expect((await build().detect())?.name, 'Mara');
    });

    // ── Token-aware name collision (was raw substring, suppressing guests) ─────
    test('does NOT suppress a guest sharing a substring with host/user, but '
        'still rejects a shared whole-name token', () async {
      // host "Ed" — "Fred"/"Ned" contain "ed" but are distinct people.
      eval = '{"name": "Fred", "descriptor": "the barkeep"}';
      expect((await build(host: 'Ed').detect())?.name, 'Fred');
      // host "Sam" vs "Samuel"; host "Ann" vs "Joanne".
      eval = '{"name": "Samuel", "descriptor": "x"}';
      expect((await build(host: 'Sam').detect())?.name, 'Samuel');
      eval = '{"name": "Joanne", "descriptor": "x"}';
      expect((await build(host: 'Ann').detect())?.name, 'Joanne');
      eval = '{"name": "Mara Vance", "descriptor": "x"}';
      expect(await build(host: 'Mara').detect(), isNull);
      eval = '{"name": "Dr. Mara Vance", "descriptor": "x"}';
      expect(await build(host: 'Mara Vance').detect(), isNull);
    });
  });
}
