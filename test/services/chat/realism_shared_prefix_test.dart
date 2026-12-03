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

import 'package:front_porch_ai/services/chat/chat.dart';

void main() {
  const ambitions = [(text: 'open her own bakery', progress: 30)];

  String prefix() => RealismPromptBuilder.judgePrefix(
    charName: 'Vera',
    userName: 'Sam',
    dossier: 'DOSSIER\n',
    standing: 'STANDING\n',
    preferences: 'PREFS\n',
    ambitions: ambitions,
  );

  group('byte-identical prefix across every judge', () {
    test('relationship, emotional, narrative and one-shot all open with it', () {
      final p = prefix();
      expect(p.length, greaterThan(400), reason: 'a trivial prefix shares nothing');

      final rel = RealismPromptBuilder.relationshipEvalPrompt(
        charName: 'Vera',
        userName: 'Sam',
        dossier: 'DOSSIER\n',
        standing: 'STANDING\n',
        recent: 'Sam: hey',
        preferences: 'PREFS\n',
        ambitions: ambitions,
      );
      final emo = RealismPromptBuilder.emotionalEvalPrompt(
        charName: 'Vera',
        userName: 'Sam',
        dossier: 'DOSSIER\n',
        standing: 'STANDING\n',
        recent: 'Sam: hey',
        arousalEnabled: true,
        arousalLevel: 10,
        preferences: 'PREFS\n',
        ambitions: ambitions,
      );
      final narr = RealismPromptBuilder.narrativeEvalPrompt(
        charName: 'Vera',
        userName: 'Sam',
        dossier: 'DOSSIER\n',
        standing: 'STANDING\n',
        recent: 'Sam: hey',
        preferences: 'PREFS\n',
        ambitions: ambitions,
      );
      final oneShot = RealismPromptBuilder.oneShotEvalPrompt(
        charName: 'Vera',
        userName: 'Sam',
        dossier: 'DOSSIER\n',
        standing: 'STANDING\n',
        recent: 'Sam: hey',
        arousalEnabled: true,
        arousalLevel: 10,
        preferences: 'PREFS\n',
        ambitions: ambitions,
      );

      for (final judge in [rel, emo, narr, oneShot]) {
        expect(
          judge.startsWith(p),
          isTrue,
          reason:
              'one drifted first byte means that judge re-prefills its '
              'whole context every turn — the exact cost the shared prefix '
              'exists to remove. Compose from judgePrefix; never re-inline.',
        );
      }

      expect(rel.substring(p.length), contains('"relationship_delta"'));
      expect(emo.substring(p.length), contains('"emotion_intensity"'));
      expect(narr.substring(p.length), contains('"fixation_topic"'));
      expect(narr.substring(p.length), contains('not generic story beats'));
    });

    test('the rubrics come before the recent window in every judge', () {
      final rel = RealismPromptBuilder.relationshipEvalPrompt(
        charName: 'Vera',
        userName: 'Sam',
        dossier: '',
        standing: '',
        recent: 'Sam: hey',
      );
      expect(rel.indexOf('- "relationship_delta"'), lessThan(rel.indexOf('\nRecent conversation:')));
    });
  });

  test('open and ended goals ride after the prefix, never inside it', () {
    final p = prefix();
    const open = ['win the harvest fair'];
    const ended = ['finished: mend the porch steps'];
    final narr = RealismPromptBuilder.narrativeEvalPrompt(
      charName: 'Vera',
      userName: 'Sam',
      dossier: 'DOSSIER\n',
      standing: 'STANDING\n',
      recent: 'Sam: hey',
      preferences: 'PREFS\n',
      ambitions: ambitions,
      openGoals: open,
      recentEnded: ended,
    );
    final oneShot = RealismPromptBuilder.oneShotEvalPrompt(
      charName: 'Vera',
      userName: 'Sam',
      dossier: 'DOSSIER\n',
      standing: 'STANDING\n',
      recent: 'Sam: hey',
      arousalEnabled: false,
      arousalLevel: 0,
      preferences: 'PREFS\n',
      ambitions: ambitions,
      openGoals: open,
      recentEnded: ended,
    );
    for (final judge in [narr, oneShot]) {
      expect(judge.startsWith(p), isTrue);
      final tail = judge.substring(p.length);
      expect(tail, contains('Already wants: "win the harvest fair"'));
      expect(tail, contains('Lately finished: mend the porch steps'));
    }
    expect(p, isNot(contains('harvest fair')));
  });
}
