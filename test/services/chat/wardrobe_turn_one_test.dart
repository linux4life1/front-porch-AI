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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/inventory_injection.dart';

InventoryInjection make({
  CharacterCard? active,
  List<CharacterCard> group = const [],
  String speakerId = '',
  Map<String, Pockets> records = const {},
}) => InventoryInjection(
  getActiveCharacter: () => active,
  getIsGroupNonObserverMode: () => group.isNotEmpty,
  getCurrentSpeakerIdForRealism: () => speakerId,
  getGroupCharacters: () => group,
  getCharacterIdFromCard: (c) => c.name,
  getCurrentDay: () => 0,
  getPockets: (id) => records[id],
);

CharacterCard authored() => CharacterCard(
  name: 'Jennifer',
  frontPorchExtensions: FrontPorchExtensions(
    inventory: Pockets.cardJsonFrom(worn: const ['flour-dusted apron (well-worn)'], carrying: const ['shop keys']),
  ),
);

void main() {
  group('what turn 1 actually gets', () {
    test('with the record seeded, the prompt names her wardrobe', () {
      final card = authored();
      final seeded = Pockets.fromJson(card.frontPorchExtensions!.inventory);

      final txt = make(active: card, records: {'Jennifer': seeded}).buildInventoryInjection();

      expect(txt, contains('flour-dusted apron (well-worn)'));
      expect(txt, contains('shop keys'));
      expect(txt, startsWith('Jennifer is'), reason: 'stated as fact, so the model can simply write her wearing it');
    });

    test('WITHOUT the seed the prompt is silent — the bug, stated', () {
      final txt = make(active: authored(), records: const {}).buildInventoryInjection();

      expect(txt, isEmpty);
    });

    test('the seed carries condition into that first prompt', () {
      final card = CharacterCard(
        name: 'Jennifer',
        frontPorchExtensions: FrontPorchExtensions(
          inventory: Pockets.cardJsonFrom(worn: const ['sundress (rain-soaked)'], carrying: const []),
        ),
      );

      final txt = make(
        active: card,
        records: {'Jennifer': Pockets.fromJson(card.frontPorchExtensions!.inventory)},
      ).buildInventoryInjection();

      expect(txt, contains('sundress (rain-soaked)'));
    });

    test('a card with no wardrobe still says nothing', () {
      final txt = make(
        active: CharacterCard(name: 'Jennifer'),
        records: {'Jennifer': Pockets.fromJson(CharacterCard(name: 'Jennifer').frontPorchExtensions?.inventory)},
      ).buildInventoryInjection();

      expect(
        txt,
        isEmpty,
        reason:
            'seeding must not turn "nothing authored" into a fragment '
            'claiming she is carrying nothing, which reads as a fact about her',
      );
    });

    test('in a group each member gets THEIR OWN starting kit', () {
      final jen = authored();
      final sam = CharacterCard(
        name: 'Sam',
        frontPorchExtensions: FrontPorchExtensions(
          inventory: Pockets.cardJsonFrom(worn: const ['leather jacket'], carrying: const []),
        ),
      );
      final records = {
        for (final c in [jen, sam]) c.name: Pockets.fromJson(c.frontPorchExtensions!.inventory),
      };

      final txt = make(group: [jen, sam], speakerId: 'Sam', records: records).buildInventoryInjection();

      expect(txt, contains('leather jacket'));
      expect(txt, isNot(contains('apron')), reason: 'Sam must not be narrated wearing Jennifer\'s apron');
    });
  });
}
