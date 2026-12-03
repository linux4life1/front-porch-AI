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
import 'package:front_porch_ai/services/chat/preference_phrases.dart';
import 'package:front_porch_ai/services/chat/realism_prompt_builder.dart';

String block({
  List<String> likes = const [],
  List<String> dislikes = const [],
  List<String> into = const [],
  List<String> notInto = const [],
}) => RealismPromptBuilder.preferencesBlock(
  charName: 'Alice',
  likes: likes,
  dislikes: dislikes,
  intimateInto: into,
  intimateNotInto: notInto,
);

({String relationship, String emotional, String oneShot}) prompts(String prefs) {
  const common = (
    charName: 'Alice',
    userName: 'Sam',
    dossier: 'Who Alice is …\n\n',
    standing: 'Where things stand …\n\n',
    recent: 'Sam: hello\nAlice: hi',
  );
  return (
    relationship: RealismPromptBuilder.relationshipEvalPrompt(
      charName: common.charName,
      userName: common.userName,
      dossier: common.dossier,
      standing: common.standing,
      recent: common.recent,
      preferences: prefs,
    ),
    emotional: RealismPromptBuilder.emotionalEvalPrompt(
      charName: common.charName,
      userName: common.userName,
      dossier: common.dossier,
      standing: common.standing,
      recent: common.recent,
      arousalEnabled: false,
      arousalLevel: 0,
      preferences: prefs,
    ),
    oneShot: RealismPromptBuilder.oneShotEvalPrompt(
      charName: common.charName,
      userName: common.userName,
      dossier: common.dossier,
      standing: common.standing,
      recent: common.recent,
      arousalEnabled: false,
      arousalLevel: 0,
      preferences: prefs,
    ),
  );
}

void main() {
  group('the block itself', () {
    test('names both everyday sides and tells the judge to weigh them', () {
      final txt = block(likes: ['being read to', 'thunderstorms'], dislikes: ['being interrupted']);
      expect(txt, contains('drawn to being read to, thunderstorms'));
      expect(txt, contains('put off by being interrupted'));
      expect(txt, contains('lands harder'));
      expect(txt, contains('Do not invent preferences beyond these'));
    });

    test('it asks the judge to name the preference in the reason', () {
      final txt = block(likes: ['being read to']);
      expect(txt, contains('SAY SO'));
      expect(txt, contains("that score's reason"));
    });

    test('the intimate pair renders when the caller passes it', () {
      final txt = block(into: ['slow mornings'], notInto: ['an audience']);
      expect(txt, contains('warms to slow mornings'));
      expect(txt, contains('not interested in an audience'));
    });

    test('a character with no preferences costs nothing at all', () {
      expect(block(), isEmpty);
      expect(block(likes: const ['', '   ']), isEmpty);
    });

    test('the cap bounds the prompt, not the card', () {
      final many = [for (var i = 0; i < 12; i++) 'thing$i'];
      final txt = block(likes: many);
      expect(txt, contains('thing0'));
      expect(txt, contains('thing${kMaxPreferencePhrases - 1}'));
      expect(txt, isNot(contains('thing$kMaxPreferencePhrases')));
    });
  });

  group('one-shot vs multi-call parity (CLAUDE.md, strict)', () {
    final prefs = block(likes: ['thunderstorms'], dislikes: ['crowds']);

    test('all three judge prompts carry the SAME block, byte for byte', () {
      final p = prompts(prefs);
      expect(p.relationship, contains(prefs));
      expect(p.emotional, contains(prefs));
      expect(p.oneShot, contains(prefs));
    });

    test('and all three omit it entirely when there is nothing to say', () {
      final p = prompts('');
      for (final text in [p.relationship, p.emotional, p.oneShot]) {
        expect(text, isNot(contains('Specifically, Alice is')));
        expect(text, isNot(contains('Do not invent preferences')));
      }
    });

    test('the block sits inside the shared subjectivity frame in each', () {
      final p = prompts(prefs);
      for (final text in [p.relationship, p.emotional, p.oneShot]) {
        final anchor = text.indexOf('What genuinely reaches someone');
        final blockAt = text.indexOf('Specifically, Alice is');
        expect(anchor, greaterThan(-1));
        expect(blockAt, greaterThan(anchor));
        expect(blockAt - anchor, lessThan(400), reason: 'must follow directly');
      }
    });
  });

  group('regen determinism', () {
    test('the same card produces the same block every time', () {
      final a = block(likes: ['a', 'b', 'c'], dislikes: ['d']);
      final b = block(likes: ['a', 'b', 'c'], dislikes: ['d']);
      expect(a, b);
    });
  });
}
