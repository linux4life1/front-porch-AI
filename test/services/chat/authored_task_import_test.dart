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
import 'package:front_porch_ai/services/web/util/util.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('§1 the card still carries the task nobody authors any more', () {
    test('current_task survives a full JSON round-trip', () {
      final saved = FrontPorchExtensions(currentTask: 'Find the missing artifact');

      final restored = FrontPorchExtensions.fromJson(saved.toJson());

      expect(
        restored.currentTask,
        'Find the missing artifact',
        reason:
            'the field has no editor left, so this round-trip is the only '
            'thing keeping a pre-swap card whole — the chat reads it here to '
            'seed the starting objective',
      );
    });

    test('a card that never had a task reads back empty, not null', () {
      final restored = FrontPorchExtensions.fromJson(FrontPorchExtensions().toJson());

      expect(
        restored.currentTask,
        '',
        reason:
            'empty is the "nothing to import" signal the entry paths test '
            'for; a null here would throw on first chat entry instead',
      );
    });
  });

  group('§2 a web edit must not wipe the stored task', () {
    test('a payload with no currentTask key keeps the base value', () {
      final base = FrontPorchExtensions(currentTask: 'Survive the first day');

      final saved = frontPorchFromFields({
        'realismEnabled': true,
        'ambitions': ['open her own bakery'],
      }, base: base);

      expect(
        saved.currentTask,
        'Survive the first day',
        reason:
            'the web form no longer sends this key; falling back to a '
            'default here would erase an old card\'s quest the first time its '
            'owner edited anything about it from a phone',
      );
      expect(saved.ambitions, ['open her own bakery']);
    });

    test('the bridge still hands the task back out', () {
      final json = frontPorchToJson(FrontPorchExtensions(currentTask: 'Guard the north gate'));

      expect(
        json['currentTask'],
        'Guard the north gate',
        reason:
            'the form does not draw it, but /detail must still return it '
            'or the very next save has nothing to send back',
      );
    });
  });
}
