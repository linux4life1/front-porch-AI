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

import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/models/chat_message.dart';
import 'package:front_porch_ai/services/chat/group_speaker_resolution.dart';
import 'package:front_porch_ai/utils/character_id.dart';

CharacterCard _member(String name, String image) => CharacterCard(name: name)..imagePath = '/library/$image.png';

ChatMessage _from(String sender, {String? characterId}) =>
    ChatMessage(text: 'something they said', isUser: false, sender: sender, characterId: characterId);

void main() {
  group('resolving which group member a message belongs to', () {
    test('two members sharing a display name resolve by stamped id', () {
      final alexA = _member('Alex', 'Alex_1111');
      final alexB = _member('Alex', 'Alex_2222');
      final cast = [alexA, alexB];

      final fromB = _from('Alex', characterId: alexB.stableGroupId);
      expect(
        resolveGroupSpeakerForMessage(cast, fromB)?.stableGroupId,
        alexB.stableGroupId,
        reason: 'the stamped id is the only thing that tells the two apart',
      );

      final fromA = _from('Alex', characterId: alexA.stableGroupId);
      expect(resolveGroupSpeakerForMessage(cast, fromA)?.stableGroupId, alexA.stableGroupId);
    });

    test('duplicate names with NO stamped id refuse rather than guess', () {
      final cast = [_member('Alex', 'Alex_1111'), _member('Alex', 'Alex_2222')];
      expect(
        resolveGroupSpeakerForMessage(cast, _from('Alex')),
        isNull,
        reason: 'refusing is the only safe answer; the caller must skip',
      );
    });

    test('a sender who is no longer in the cast refuses', () {
      final cast = [_member('Aerin', 'Aerin_1'), _member('Bo', 'Bo_2')];
      expect(resolveGroupSpeakerForMessage(cast, _from('Departed')), isNull);
      expect(
        resolveGroupSpeakerForMessage(cast, _from('Departed', characterId: 'Ghost_9')),
        isNull,
        reason:
            'a stamped id that matches nobody must not fall through to '
            'the name, and must not fall through to the first member',
      );
    });

    test('the stamped id wins even when a DIFFERENT member matches the name', () {
      final aerin = _member('Aerin', 'Aerin_1');
      final renamed = _member('Aerin', 'Bo_2'); // was Bo, now also called Aerin
      final cast = [aerin, renamed];

      final msg = _from('Aerin', characterId: renamed.stableGroupId);
      expect(
        resolveGroupSpeakerForMessage(cast, msg)?.stableGroupId,
        renamed.stableGroupId,
        reason: 'identity is the id, not the label on it',
      );
    });

    test('an ORPHANED stamp falls through to a unique name, on purpose', () {
      final cast = [_member('Aerin', 'Aerin_NEW'), _member('Bo', 'Bo_2')];
      final oldMsg = _from('Aerin', characterId: 'Aerin_OLD_DELETED');
      expect(resolveGroupSpeakerForMessage(cast, oldMsg)?.name, 'Aerin');
    });

    test('an orphaned stamp does NOT fall through to an ambiguous name', () {
      final cast = [_member('Alex', 'Alex_1'), _member('Alex', 'Alex_2')];
      expect(resolveGroupSpeakerForMessage(cast, _from('Alex', characterId: 'Gone')), isNull);
    });

    test('a unique name still resolves when there is no stamped id', () {
      final cast = [_member('Aerin', 'Aerin_1'), _member('Bo', 'Bo_2')];
      expect(resolveGroupSpeakerForMessage(cast, _from('Bo'))?.name, 'Bo');
    });

    test('an empty cast refuses instead of throwing', () {
      expect(resolveGroupSpeakerForMessage(const [], _from('Anyone')), isNull);
    });

    test('an empty stamped id falls back to the name rather than matching '
        'a member whose id is also empty', () {
      final cast = [_member('Aerin', 'Aerin_1'), _member('Bo', 'Bo_2')];
      expect(resolveGroupSpeakerForMessage(cast, _from('Bo', characterId: ''))?.name, 'Bo');
    });
  });
}
