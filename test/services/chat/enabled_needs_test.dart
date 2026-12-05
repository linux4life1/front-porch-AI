// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Pins the shared helper the fix adds (/workspace/sow/rn-spec.md item 1):
//   lib/services/chat/enabled_needs.dart
//     needsOffOf(CharacterCard?) -> List<String>
//     enabledNeedKeys(CharacterCard?) -> List<String>  (canonical order)
//     visibleNeedsFor(vector, card)  == today's visibleNeeds semantics
// Real card model + the real NeedsSimulation.needKeys / visibleNeeds as the
// oracle. On Rawhide this file does not compile (the library is missing).

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/body_clock.dart' show visibleNeeds;
import 'package:front_porch_ai/services/chat/enabled_needs.dart';
import 'package:front_porch_ai/services/chat/needs_simulation.dart';

CharacterCard _card({List<String>? off, bool withExt = true}) => CharacterCard(
  name: 'Mara', firstMessage: 'Evening.', personality: 'calm', imagePath: '/tmp/rn-mara.png', frontPorchExtensions: withExt
      ? FrontPorchExtensions(needsSimEnabled: true, needsOff: off ?? []) : null,
);

void main() {
  const canonical = [
    'hunger', 'bladder', 'energy', 'social', 'fun', 'hygiene', 'comfort',
  ];

  test('the canonical order is NeedsSimulation.needKeys', () {
    expect(NeedsSimulation.needKeys, canonical);
  });

  group('enabledNeedKeys', () {
    test(
      'a card with no off list keeps all seven, and off removes them in canonical order', () {
        // A null card and a card without Front Porch extensions both mean "all on".
        expect(enabledNeedKeys(null), canonical);
        expect(enabledNeedKeys(_card(withExt: false)), canonical);

        expect(enabledNeedKeys(_card(off: ['hygiene', 'fun'])), [
          'hunger', 'bladder', 'energy', 'social', 'comfort',
        ]);
        // The order of the off list does not change the output order.
        expect(
          enabledNeedKeys(_card(off: ['fun', 'hygiene'])), enabledNeedKeys(_card(off: ['hygiene', 'fun'])),
        );

        expect(enabledNeedKeys(_card(off: List.of(canonical))), isEmpty);
      },
    );
  });

  group('needsOffOf', () {
    test(
      'the card\'s own off list, and empty when there is no card or no extensions', () {
        expect(needsOffOf(null), isEmpty);
        expect(needsOffOf(_card(withExt: false)), isEmpty);
        expect(needsOffOf(_card(off: ['hygiene', 'fun'])), ['hygiene', 'fun']);
      },
    );
  });

  group('visibleNeedsFor matches today\'s visibleNeeds exactly', () {
    final vector = {
      'hunger': 58, 'bladder': 70, 'energy': 40, 'social': 65, 'fun': 50, 'hygiene': 30, 'comfort': 90,
    };

    test(
      'an empty off list passes the vector through, and off hides exactly those keys', () {
        // Same instance, like visibleNeeds (folded from the PR's own pin).
        expect(visibleNeedsFor(vector, _card()), same(vector));
        expect(visibleNeedsFor(vector, null), same(vector));

        final got = visibleNeedsFor(vector, _card(off: ['hygiene', 'fun']));
        expect(got, visibleNeeds(vector, ['hygiene', 'fun']));
        expect(got.keys, ['hunger', 'bladder', 'energy', 'social', 'comfort']);

        expect(
          visibleNeedsFor(vector, _card(off: List.of(canonical))), visibleNeeds(vector, canonical),
        );
      },
    );
  });
}
