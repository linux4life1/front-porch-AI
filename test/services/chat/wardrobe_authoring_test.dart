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

// The authoring half of Pockets & Wardrobe: chip text <-> the card's
// `frontPorchExtensions.inventory` map.
//
// Everything else about this feature already shipped — the eval, the injection,
// the sidebar row, the receipts, the settings switch. The only way to give a
// character something to START a chat with was to hand-edit the card JSON, so
// the release note's "characters you download can arrive already holding
// things, if their author set that up" described something no author could
// actually do.
//
// THE DESIGN DECISION UNDER TEST. Items carry a free-text condition
// ("rain-soaked", "half-eaten") but a chip editor holds plain strings. Rather
// than grow a second field per item, the chip text IS the item as it reads —
// `sundress (rain-soaked)` — which is already the string the sidebar, the
// receipts and the prompt all show. `PocketItem.parseDisplay` is the inverse.
//
// That split is not information-preserving in the naive sense and is not meant
// to be: "pepper spray (small)" re-splits as name + state. What it preserves is
// the DISPLAY STRING, and display is what gets injected and shown — so the
// re-split is invisible from every direction a user or a model can look. The
// first group below is that claim, stated as a property.

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/services/chat/chat.dart'
    show PocketItem, Pockets, kMaxWorn;

void main() {
  group('display round-trips exactly — the property the design rests on', () {
    // If any of these ever fails, the editor is silently rewriting what the
    // author typed, which is the one thing it must never do.
    test('every chip text an author could type comes back unchanged', () {
      for (final text in const [
        'car keys', 'sundress (rain-soaked)', 'iron sword (notched, needs sharpening)',
        'pepper spray (small)', // brackets that are arguably part of the name
        'a candy bar (half-eaten)',
        '(nothing)', // no name half
        'keys ()', // no state half
        'a (b) c', // brackets, but not trailing
      ]) {
        expect(
          PocketItem.parseDisplay(text).display, text, reason: 'the author typed this and must get this back',
        );
      }
    });
  });

  group('the split itself', () {
    test('a bracket becomes the condition, and nothing else moves', () {
      final trailing = PocketItem.parseDisplay('sundress (rain-soaked)');
      expect(trailing.name, 'sundress');
      expect(trailing.state, 'rain-soaked');

      final bare = PocketItem.parseDisplay('car keys');
      expect(bare.name, 'car keys');
      expect(bare.state, isEmpty);

      // "(nothing)" has no name; "keys ()" has no condition. Splitting either
      // would produce an item that renders differently from what was typed.
      expect(PocketItem.parseDisplay('(nothing)').name, '(nothing)');
      expect(PocketItem.parseDisplay('(nothing)').state, isEmpty);
      expect(PocketItem.parseDisplay('keys ()').name, 'keys ()');
      expect(PocketItem.parseDisplay('keys ()').state, isEmpty);

      final two = PocketItem.parseDisplay('flask (dented) (empty)');
      expect(two.name, 'flask (dented)');
      expect(two.state, 'empty');
      expect(two.display, 'flask (dented) (empty)');

      // Not cosmetic: these strings land inside a prompt, so a newline would
      // let an item name open what looks like a new section.
      expect(PocketItem.parseDisplay('  car   keys \n').name, 'car keys');
    });
  });

  group('cardJsonFrom is the ONE normalization for all three editors', () {
    test(
      'every rule it applies on the way in, and the round trip it enables', () {
        final json = Pockets.cardJsonFrom(
          worn: ['flour-dusted apron (well-worn)'], carrying: ['shop keys'],
        );

        final back = Pockets.fromJson(json);
        expect(back.worn.single.name, 'flour-dusted apron');
        expect(back.worn.single.state, 'well-worn');
        expect(back.carrying.single.name, 'shop keys');

        final blanks = Pockets.cardJsonFrom(
          worn: ['', '   ', 'apron'], carrying: const [],
        );
        expect((blanks['worn'] as List), hasLength(1));

        final long = Pockets.cardJsonFrom(
          worn: ['${'x' * 200} (${'y' * 200})'], carrying: const [],
        );
        final capped = Pockets.fromJson(long).worn.single;
        expect(capped.name.length, lessThanOrEqualTo(60));
        expect(capped.state.length, lessThanOrEqualTo(60));

        final many = Pockets.cardJsonFrom(
          worn: [for (var i = 0; i < kMaxWorn + 5; i++) 'thing $i'], carrying: const [],
        );
        expect((many['worn'] as List), hasLength(kMaxWorn));

        // Type it, save it, reopen the editor, save again — the second save must
        // produce the same card as the first or the field creeps on every edit.
        const worn = ['sundress (rain-soaked)'];
        const carrying = ['car keys', 'a candy bar (half-eaten)'];

        final first = Pockets.cardJsonFrom(worn: worn, carrying: carrying);
        final reopened = Pockets.fromJson(first);
        final second = Pockets.cardJsonFrom(
          worn: reopened.wornDisplay, carrying: reopened.carryingDisplay,
        );

        expect(second, first);
        expect(reopened.wornDisplay, worn);
        expect(reopened.carryingDisplay, carrying);
      },
    );
  });

  group('an empty wardrobe must stay ABSENT from the card', () {
    // Load-bearing beyond tidiness. CharacterCard.toJson emits the key only
    // when the map is non-empty, and two PROTECTED goldens
    // (test/golden/_goldens/card/v25_full.golden.json and
    // creator/saved_card.golden.json) pin serialized cards that contain no
    // `inventory` key. If an editor with empty chip lists started writing
    // `{"worn": [], "carrying": []}`, every card written by every surface would
    // gain a key, both goldens would change, and test-integrity.yml blocks a PR
    // that modifies a golden without a maintainer's label.
    test('the map stays empty until a real chip is there', () {
      expect(Pockets.cardJsonFrom(worn: const [], carrying: const []), isEmpty);
      expect(
        Pockets.cardJsonFrom(worn: const ['', '  '], carrying: const ['']), isEmpty,
      );
      expect(
        Pockets.cardJsonFrom(worn: const ['apron'], carrying: const []), isNotEmpty,
      );
    });
  });

  group('seeding the editor from a card', () {
    test('the chip lists come from whichever shape the card holds', () {
      final rich = Pockets.fromJson({
        'worn': [
          {'name': 'sundress', 'state': 'rain-soaked'},
        ], 'carrying': [
          {'name': 'car keys'},
        ],
      });
      expect(rich.wornDisplay, ['sundress (rain-soaked)']);
      expect(rich.carryingDisplay, ['car keys']);

      // The plain-string shape a hand-written card may use.
      final plain = Pockets.fromJson({
        'worn': ['sundress'], 'carrying': ['car keys'],
      });
      expect(plain.wornDisplay, ['sundress']);

      final none = Pockets.fromJson(null);
      expect(none.wornDisplay, isEmpty);
      expect(none.carryingDisplay, isEmpty);

      // A downloaded card with junk in the field does not break the editor.
      for (final junk in <Object?>['apron', 7, <String>[], null]) {
        expect(() => Pockets.fromJson(junk).wornDisplay, returnsNormally);
      }
    });
  });
}
