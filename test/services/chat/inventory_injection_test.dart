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

// The half of Pockets that makes the record worth keeping.
//
// An inventory nobody reads is a database. Injected, it is the difference
// between a character still holding the keys she picked up forty messages ago
// and one who is mysteriously empty-handed the moment the prose scrolled out of
// context — which is the entire problem the feature exists to solve.
//
// Two things are pinned here beyond "it renders". First, OFF MEANS OFF: with
// the switch down the caller hands back no record and the fragment must be
// absent, not stale — a frozen inventory line every turn would be worse than
// none, the same reasoning that governs the story-clock fragment. Second,
// GROUP PARITY: the fragment describes the SPEAKER. Getting that wrong is
// quiet and wrong rather than loud — one member narrated with another's
// possessions.

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/pockets.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/inventory_injection.dart';

InventoryInjection make({
  CharacterCard? active, List<CharacterCard> group = const [], String speakerId = '', Map<String, Pockets> records = const {}, int day = 0,
}) => InventoryInjection(
  getActiveCharacter: () => active, getIsGroupNonObserverMode: () => group.isNotEmpty, getCurrentSpeakerIdForRealism: () => speakerId, getGroupCharacters: () => group,
  getCharacterIdFromCard: (c) => c.name, getCurrentDay: () => day, getPockets: (id) => records[id],
);

void main() {
  final alice = CharacterCard(name: 'Alice');

  test(
    'it names what she is wearing and carrying, and says it as fact within budget', () {
      final txt = make(
        active: alice, records: {
          'Alice': Pockets(
            worn: [const PocketItem('sundress')], carrying: [const PocketItem('car keys')],
          ),
        },
      ).buildInventoryInjection();

      expect(txt, contains('Alice is wearing sundress'));
      expect(txt, contains('carrying car keys'));

      // A condition rides along with its item.
      final notched = make(
        active: alice, records: {
          'Alice': Pockets(
            carrying: [const PocketItem('iron sword', state: 'notched')],
          ),
        },
      ).buildInventoryInjection();
      expect(notched, contains('iron sword (notched)'));

      // One empty list omits its clause rather than saying "nothing".
      final wornOnly = make(
        active: alice, records: {
          'Alice': Pockets(worn: [const PocketItem('coat')]),
        },
      ).buildInventoryInjection();
      expect(wornOnly, contains('wearing coat'));
      expect(wornOnly, isNot(contains('carrying')));

      // "Keep this consistent" invites a model to narrate an inventory check.
      // Naming what she has lets it simply be true, which is the point.
      final stated = make(
        active: alice, records: {
          'Alice': Pockets(carrying: [const PocketItem('car keys')]),
        },
      ).buildInventoryInjection();
      expect(stated, isNot(contains('consistent')));
      expect(stated, isNot(contains('remember')));
      expect(stated, endsWith('.'));

      // A cluttered scene cannot eat the context budget.
      final cluttered = make(
        active: alice, records: {
          'Alice': Pockets(
            worn: [
              for (var i = 0; i < 8; i++) PocketItem('w' * 55, state: 's' * 55),
            ], carrying: [for (var i = 0; i < 8; i++) PocketItem('c' * 55)],
          ),
        },
      ).buildInventoryInjection();
      expect(
        cluttered.length, lessThanOrEqualTo(InventoryInjection.maxChars + 1),
      );
    },
  );

  test('set-aside things get their own factual sentence — same day only', () {
    // The shower case: her clothes are right there, stated as fact ("set
    // aside nearby"), never as an instruction to re-dress in them.
    final phone = Pockets(carrying: [const PocketItem('phone')]);
    applyPocketOps(phone, [
      PocketOpReport(kind: PocketOpKind.remove, item: 'her clothes'),
    ], day: 3);

    expect(
      make(
        active: alice, records: {'Alice': phone}, day: 3,
      ).buildInventoryInjection(),
      contains("Set aside nearby, still Alice's: phone"),
    );

    // Next story morning the possessions remain; expired clothing would
    // not (none here — the record had no worn items — but the filter path
    // is the same one setAsideOn pins in pockets_test).
    expect(
      make(
        active: alice, records: {'Alice': phone}, day: 4,
      ).buildInventoryInjection(), contains('phone'),
    );

    // Yesterday's set-aside clothes are the opposite case: the same day she
    // can put them back on, a night later the model must not be told.
    final sundress = Pockets(worn: [const PocketItem('red sundress')]);
    applyPocketOps(sundress, [
      PocketOpReport(kind: PocketOpKind.remove, item: 'sundress'),
    ], day: 3);

    expect(
      make(
        active: alice, records: {'Alice': sundress}, day: 3,
      ).buildInventoryInjection(), contains('red sundress'), reason: 'same day: the shower case, she can put it back on',
    );
    expect(
      make(
        active: alice, records: {'Alice': sundress}, day: 4,
      ).buildInventoryInjection(), isNot(contains('red sundress')), reason: 'a night passed — telling the model would re-dress her in it',
    );
  });

  group('off means off', () {
    test('no record, an empty record and no speaker all hand back nothing', () {
      // This is the shape the switch produces: the caller returns null when
      // Pockets is off, so the line is ABSENT rather than frozen at whatever
      // it last said.
      expect(make(active: alice).buildInventoryInjection(), isEmpty);

      expect(
        make(
          active: alice, records: {'Alice': Pockets()},
        ).buildInventoryInjection(), isEmpty,
      );

      // No speaker at all is empty, not a throw.
      expect(make().buildInventoryInjection(), isEmpty);
    });
  });

  group('group parity', () {
    final bob = CharacterCard(name: 'Bob');

    test(
      'it describes the SPEAKER, never whoever is active or a member without a record', () {
        final txt = make(
          active: alice, group: [alice, bob], speakerId: 'Bob', records: {
            'Alice': Pockets(carrying: [const PocketItem('car keys')]), 'Bob': Pockets(carrying: [const PocketItem('a lantern')]),
          },
        ).buildInventoryInjection();

        expect(txt, contains('Bob is'));
        expect(txt, contains('a lantern'));
        expect(txt, isNot(contains('car keys')));

        // A member with no record of their own stays silent rather than
        // borrowing the other member's.
        expect(
          make(
            active: alice, group: [alice, bob], speakerId: 'Bob', records: {
              'Alice': Pockets(carrying: [const PocketItem('car keys')]),
            },
          ).buildInventoryInjection(), isEmpty,
          reason: "must not borrow the other member's",
        );

        // A speaker id matching no member renders nothing.
        expect(
          make(
            active: alice, group: [alice], speakerId: 'Nobody', records: {
              'Alice': Pockets(carrying: [const PocketItem('car keys')]),
            },
          ).buildInventoryInjection(), isEmpty,
        );
      },
    );
  });
}
