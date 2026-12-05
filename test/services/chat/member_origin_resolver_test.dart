// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Phase 1 of the "one chat, changing cast" unification: pins the best-effort
// rules that reconnect a group member back to its origin library character
// (stamped origin first, unique case-insensitive name fallback, conservative
// null on any ambiguity).

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/services/chat/member_origin_resolver.dart';

/// Build a library card whose stableGroupId is the image basename ([id]), or the
/// sanitized name when [id] is omitted.
CharacterCard _card(String name, {String? id}) =>
    CharacterCard(name: name, imagePath: id != null ? '/lib/$id.png' : null);

void main() {
  group('MemberOriginResolver', () {
    final aria = _card('Aria', id: 'aria_card');
    final bob = _card('Bob', id: 'bob');
    final library = [aria, bob];
    final aria2 = _card('Aria', id: 'aria_2');

    test('a stamped origin is authoritative and wins over the name', () {
      expect(
        MemberOriginResolver.resolve(
          stampedOriginStableId: 'aria_card', memberName: 'Aria', libraryCharacters: library,
        ), same(aria),
      );
      // The stamp names Aria while the member is called Bob: the stamp still wins.
      expect(
        MemberOriginResolver.resolve(
          stampedOriginStableId: 'aria_card', memberName: 'Bob', libraryCharacters: library,
        ), same(aria),
      );
      // A whitespace-only stamp counts as no stamp, so the name fallback runs.
      expect(
        MemberOriginResolver.resolve(
          stampedOriginStableId: '   ', memberName: 'Aria', libraryCharacters: library,
        ), same(aria),
      );
    });

    test(
      'an unusable stamp falls back to a unique name, and null on ambiguity', () {
        // Stamp points at a deleted card: fall back to the unique name match.
        expect(
          MemberOriginResolver.resolve(
            stampedOriginStableId: 'deleted_card_id', memberName: 'Bob', libraryCharacters: library,
          ), same(bob),
        );
        // Same missing stamp, but the name is ambiguous: refuse rather than guess.
        expect(
          MemberOriginResolver.resolve(
            stampedOriginStableId: 'deleted_card_id', memberName: 'Aria', libraryCharacters: [aria, aria2],
          ), isNull,
        );
        expect(
          MemberOriginResolver.resolve(
            stampedOriginStableId: null, memberName: 'Aria', libraryCharacters: [aria, aria2],
          ), isNull,
        );
        expect(
          MemberOriginResolver.resolve(
            stampedOriginStableId: null, memberName: 'Nobody', libraryCharacters: library,
          ), isNull,
        );
        expect(
          MemberOriginResolver.resolve(
            stampedOriginStableId: null, memberName: '   ', libraryCharacters: library,
          ), isNull,
        );
        // An empty library has nothing to match even with a stamp.
        expect(
          MemberOriginResolver.resolve(
            stampedOriginStableId: 'aria_card', memberName: 'Aria', libraryCharacters: const [],
          ), isNull,
        );
      },
    );

    test('the legacy name fallback trims whitespace and ignores case', () {
      expect(
        MemberOriginResolver.resolve(
          stampedOriginStableId: null, memberName: 'bob', libraryCharacters: library,
        ), same(bob),
      );
      expect(
        MemberOriginResolver.resolve(
          stampedOriginStableId: null, memberName: '  ARIA  ', libraryCharacters: library,
        ), same(aria),
      );
    });

    test('resolveForCard never answers for the wrong twin', () {
      // Two cards share a name; the dbId distinguishes them.
      final rachelA = CharacterCard(
        name: 'Rachel', imagePath: '/lib/Rachel_111.png', dbId: 'db-a',
      );
      final rachelB = CharacterCard(
        name: 'Rachel', imagePath: '/lib/Rachel_222.png', dbId: 'db-b',
      );
      expect(
        MemberOriginResolver.resolveForCard(rachelB, [rachelA, rachelB]), same(rachelB),
      );

      // No dbId, so the stamp is the image basename. First-name-wins must be
      // refused when the ids differ: B has to come back as B.
      final noDbA = _card('Rachel', id: 'Rachel_111');
      final noDbB = _card('Rachel', id: 'Rachel_222');
      expect(
        MemberOriginResolver.resolveForCard(noDbB, [noDbA, noDbB]), same(noDbB),
      );
    });
  });
}
