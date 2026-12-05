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

// The item-memory feed, pure layer (2026-08-11 maintainer design): the
// applier's event emission (canonical names, applied-changes-only), the
// editorial mapper (which events are diary-worthy), and the keyword re-warm
// matcher. Deterministic end to end — the whole point is that NO model
// writes these cards, so nothing here mocks an LLM.

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/chat/journal_physics.dart';
import 'package:front_porch_ai/services/chat/pocket_journal_cards.dart';
import 'package:front_porch_ai/services/chat/pockets.dart';

PocketOpReport op(
  PocketOpKind kind, String item, {
  String to = '', String where = '',
}) => PocketOpReport(kind: kind, item: item, to: to, where: where);

void main() {
  group('the applier emits events with canonical names', () {
    test('setdown, no-ops and a bulk undress all come out right', () {
      final p = Pockets(carrying: [const PocketItem('canvas bag')]);
      final events = <PocketEvent>[];
      applyPocketOps(p, [
        op(PocketOpKind.setdown, 'the bag', where: 'by the door'),
      ], events: events);
      expect(events.single.kind, PocketOpKind.setdown);
      expect(
        events.single.item, 'canvas bag', reason: 'cards must name what the record holds, not what was typed',
      );
      expect(events.single.where, 'by the door');

      final none = <PocketEvent>[];
      applyPocketOps(Pockets(), [
        op(PocketOpKind.setdown, 'a lantern'), op(PocketOpKind.drop, 'keys'),
      ], events: none);
      expect(none, isEmpty);

      final undress = Pockets(
        worn: [const PocketItem('sundress')], carrying: [const PocketItem('phone')],
      );
      final bulk = <PocketEvent>[];
      applyPocketOps(undress, [
        op(PocketOpKind.remove, 'her clothes'),
      ], events: bulk);
      expect(bulk, hasLength(2));
      expect(bulk.every((e) => e.bulk), isTrue);
      expect(bulk.first.clothing, isTrue, reason: 'the sundress');
      expect(bulk.last.clothing, isFalse, reason: 'the phone');
    });
  });

  group('the editorial desk (itemCardsFrom)', () {
    test('diary-worthy events, the silent ones, and a change of clothes', () {
      final drafts = itemCardsFrom(const [
        PocketEvent(
          kind: PocketOpKind.setdown, item: 'car keys', where: 'on the hallway table',
        ), PocketEvent(kind: PocketOpKind.give, item: 'letter', to: 'Sam'), PocketEvent(kind: PocketOpKind.drop, item: 'candy wrapper'),
      ]);
      expect(drafts.map((d) => d.content), [
        'I set my car keys down — on the hallway table.', 'I gave my letter to Sam.', 'I parted with my candy wrapper.',
      ]);
      expect(drafts.map((d) => d.item), [
        'car keys', 'letter', 'candy wrapper',
      ]);

      // A give with no resolvable recipient still reads honestly.
      expect(
        itemCardsFrom(const [
          PocketEvent(kind: PocketOpKind.give, item: 'coin'),
        ]).single.content, 'I handed my coin over.',
      );

      // Undressing and dressing on their own are not diary material.
      expect(
        itemCardsFrom(const [
          PocketEvent(
            kind: PocketOpKind.remove, item: 'sundress', clothing: true, bulk: true,
          ), PocketEvent(kind: PocketOpKind.remove, item: 'boots', clothing: true),
        ]), isEmpty,
      );
      expect(
        itemCardsFrom(const [
          PocketEvent(kind: PocketOpKind.wear, item: 'jeans', clothing: true),
        ]), isEmpty,
      );

      // A change of clothes earns ONE combined card.
      final changed = itemCardsFrom(const [
        PocketEvent(
          kind: PocketOpKind.remove, item: 'white blouse', clothing: true,
        ), PocketEvent(
          kind: PocketOpKind.wear, item: 'green flannel shirt', clothing: true,
        ),
      ]);
      expect(
        changed.single.content, 'I changed into green flannel shirt (out of white blouse).',
      );
      expect(changed.single.item, 'green flannel shirt');
    });
  });

  group('the keyword re-warm matcher', () {
    JournalMemoryData card({
      String? kind, String? item, String category = 'item',
    }) => JournalMemoryData(
      id: 'x', sessionId: 's1', characterId: 'mara', content: 'I set my car keys down — on the hallway table.', category: category, heat: 0.1, accessCount: 0, pinned: false, dimensions: 0,
      metadata: kind == null
          ? null : '{"kind":"$kind"${item == null ? '' : ',"item":"$item"'}}',
      createdAt: DateTime(2026), lastAccessedAt: DateTime(2026), updatedAt: DateTime(2026),
    );

    test('a named item resurfaces its card; nothing else rides the path', () {
      final namedTokens = itemNameTokens('Where did I leave my keys?');
      expect(
        JournalPhysics.itemCardMentioned(
          card(kind: 'item', item: 'car keys'), namedTokens,
        ), isTrue, reason: '"keys" intersects {car, keys} — the no-RAG floor',
      );

      final rememberTokens = itemNameTokens('remember the keys?');
      expect(
        JournalPhysics.itemCardMentioned(card(kind: null), rememberTokens), isFalse, reason: 'feelings have no trigger words — that is what cosine is for',
      );

      expect(
        JournalPhysics.itemCardMentioned(
          card(kind: 'item', item: 'car keys'), itemNameTokens('the porch light hums in the dusk'),
        ), isFalse,
      );

      // "my", "the", "of" are filler; "it" is under the length floor — a
      // greedy tokenizer here would make every turn mention everything.
      expect(itemNameTokens('my the of it an'), isEmpty);
    });
  });
}
