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

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/services/chat/chat.dart' show PocketItem, Pockets, kMaxWorn;

void main() {
  group('display round-trips exactly — the property the design rests on', () {
    const cases = [
      'car keys',
      'sundress (rain-soaked)',
      'iron sword (notched, needs sharpening)',
      'pepper spray (small)', // brackets that are arguably part of the name
      'a candy bar (half-eaten)',
      '(nothing)', // no name half
      'keys ()', // no state half
      'a (b) c', // brackets, but not trailing
    ];

    for (final text in cases) {
      test('"$text"', () {
        expect(PocketItem.parseDisplay(text).display, text, reason: 'the author typed this and must get this back');
      });
    }
  });

  group('the split itself', () {
    test('a trailing bracket becomes the condition', () {
      final i = PocketItem.parseDisplay('sundress (rain-soaked)');
      expect(i.name, 'sundress');
      expect(i.state, 'rain-soaked');
    });

    test('no brackets means no condition', () {
      final i = PocketItem.parseDisplay('car keys');
      expect(i.name, 'car keys');
      expect(i.state, isEmpty);
    });

    test('an empty half on either side is part of the name', () {
      expect(PocketItem.parseDisplay('(nothing)').name, '(nothing)');
      expect(PocketItem.parseDisplay('(nothing)').state, isEmpty);
      expect(PocketItem.parseDisplay('keys ()').name, 'keys ()');
      expect(PocketItem.parseDisplay('keys ()').state, isEmpty);
    });

    test('only the LAST bracket group is considered', () {
      final i = PocketItem.parseDisplay('flask (dented) (empty)');
      expect(i.name, 'flask (dented)');
      expect(i.state, 'empty');
      expect(i.display, 'flask (dented) (empty)');
    });

    test('whitespace is collapsed, as everywhere else items are cleaned', () {
      expect(PocketItem.parseDisplay('  car   keys \n').name, 'car keys');
    });
  });

  group('cardJsonFrom is the ONE normalization for all three editors', () {
    test('builds the card map both editors and the runtime read', () {
      final json = Pockets.cardJsonFrom(worn: ['flour-dusted apron (well-worn)'], carrying: ['shop keys']);

      final back = Pockets.fromJson(json);
      expect(back.worn.single.name, 'flour-dusted apron');
      expect(back.worn.single.state, 'well-worn');
      expect(back.carrying.single.name, 'shop keys');
    });

    test('blank and whitespace-only chips are dropped', () {
      final json = Pockets.cardJsonFrom(worn: ['', '   ', 'apron'], carrying: const []);
      expect((json['worn'] as List), hasLength(1));
    });

    test('over-long text is capped rather than rejected', () {
      final json = Pockets.cardJsonFrom(worn: ['${'x' * 200} (${'y' * 200})'], carrying: const []);
      final i = Pockets.fromJson(json).worn.single;
      expect(i.name.length, lessThanOrEqualTo(60));
      expect(i.state.length, lessThanOrEqualTo(60));
    });

    test('more items than the cap keeps the cap, not the extras', () {
      final json = Pockets.cardJsonFrom(worn: [for (var i = 0; i < kMaxWorn + 5; i++) 'thing $i'], carrying: const []);
      expect((json['worn'] as List), hasLength(kMaxWorn));
    });

    test('a full editor round trip is stable', () {
      const worn = ['sundress (rain-soaked)'];
      const carrying = ['car keys', 'a candy bar (half-eaten)'];

      final first = Pockets.cardJsonFrom(worn: worn, carrying: carrying);
      final reopened = Pockets.fromJson(first);
      final second = Pockets.cardJsonFrom(worn: reopened.wornDisplay, carrying: reopened.carryingDisplay);

      expect(second, first);
      expect(reopened.wornDisplay, worn);
      expect(reopened.carryingDisplay, carrying);
    });
  });

  group('an empty wardrobe must stay ABSENT from the card', () {
    test('no chips at all produces an empty map', () {
      expect(Pockets.cardJsonFrom(worn: const [], carrying: const []), isEmpty);
    });

    test('only blank chips also produces an empty map', () {
      expect(Pockets.cardJsonFrom(worn: const ['', '  '], carrying: const ['']), isEmpty);
    });

    test('one real item is enough to produce a map', () {
      expect(Pockets.cardJsonFrom(worn: const ['apron'], carrying: const []), isNotEmpty);
    });
  });

  group('seeding the editor from a card', () {
    test('reads the rich shape an app-authored card stores', () {
      final p = Pockets.fromJson({
        'worn': [
          {'name': 'sundress', 'state': 'rain-soaked'},
        ],
        'carrying': [
          {'name': 'car keys'},
        ],
      });
      expect(p.wornDisplay, ['sundress (rain-soaked)']);
      expect(p.carryingDisplay, ['car keys']);
    });

    test('reads the plain-string shape a hand-written card may use', () {
      final p = Pockets.fromJson({
        'worn': ['sundress'],
        'carrying': ['car keys'],
      });
      expect(p.wornDisplay, ['sundress']);
    });

    test('a card with no inventory seeds empty chip lists', () {
      final p = Pockets.fromJson(null);
      expect(p.wornDisplay, isEmpty);
      expect(p.carryingDisplay, isEmpty);
    });

    test('a downloaded card with junk in the field does not break the editor', () {
      for (final junk in <Object?>['apron', 7, <String>[], null]) {
        expect(() => Pockets.fromJson(junk).wornDisplay, returnsNormally);
      }
    });
  });
}
