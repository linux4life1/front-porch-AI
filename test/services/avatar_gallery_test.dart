// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Unit tests for the pure avatar-gallery ("looks") logic — filtering,
// plain-chat display resolution, and chevron flipping. Storage-agnostic (the
// per-chat selection is an input), so no DB/session dependency.

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/models/avatar_image.dart';
import 'package:front_porch_ai/services/avatar_gallery.dart';

AvatarImage _look(String id, {int order = 0}) => AvatarImage(
  id: id, characterId: 'c1', filename: '$id.png', label: AvatarImage.lookLabel, displayOrder: order, createdAt: DateTime.fromMillisecondsSinceEpoch(0),
);

AvatarImage _expr(String id, String emotion, {int order = 0}) => AvatarImage(
  id: id, characterId: 'c1', filename: '$id.png', label: emotion, displayOrder: order, createdAt: DateTime.fromMillisecondsSinceEpoch(0),
);

void main() {
  group('AvatarImage look tagging + folder resolution', () {
    test(
      'the sentinel label decides the subfolder, and a legacy avatar is not a look', () {
        expect(_look('a').isLook, isTrue);
        expect(_look('a').subfolder, 'looks');
        expect(_expr('b', 'joy').isLook, isFalse);
        expect(_expr('b', 'joy').subfolder, 'avatars');

        // A null-label (legacy) avatar is NOT a look — the sentinel is required.
        final legacy = AvatarImage(
          id: 'x', characterId: 'c1', filename: 'x.png', displayOrder: 0, createdAt: DateTime.fromMillisecondsSinceEpoch(0),
        );
        expect(legacy.isLook, isFalse);
        expect(legacy.subfolder, 'avatars');

        // resolveFile picks looks/ vs avatars/ off the character base folder.
        expect(
          _look('a').resolveFile('/chars/Carly').path, '/chars/Carly/looks/a.png',
        );
        expect(
          _expr('b', 'joy').resolveFile('/chars/Carly').path, '/chars/Carly/avatars/b.png',
        );
      },
    );
  });

  group('looksFrom / expressionsFrom partitioning', () {
    final mixed = [
      _expr('e1', 'joy', order: 0), _look('l2', order: 2), _expr('e2', 'anger', order: 1), _look('l1', order: 1),
    ];

    test(
      'each partition keeps only its own kind, ordered, and null is empty', () {
        final looks = looksFrom(mixed);
        expect(looks.map((l) => l.id), ['l1', 'l2']);

        final exprs = expressionsFrom(mixed);
        expect(exprs.map((e) => e.id).toSet(), {'e1', 'e2'});
        expect(exprs.every((e) => !e.isLook), isTrue);

        expect(looksFrom(null), isEmpty);
        expect(expressionsFrom(null), isEmpty);
      },
    );
  });

  group('buildFaceRing (plain-chat face ring order)', () {
    final looks = [_look('l1', order: 0), _look('l2', order: 1)];

    test('the portrait leads unless a favourite takes slot 0', () {
      // No favourite, portrait present.
      expect(buildFaceRing(looks: looks, hasImagePath: true, favorite: null), [
        kPortraitFaceId, 'l1', 'l2',
      ]);
      // No image path, so no portrait.
      expect(buildFaceRing(looks: looks, hasImagePath: false, favorite: null), [
        'l1', 'l2',
      ]);

      // A favourite look leads and is deduped out of its old slot.
      expect(
        buildFaceRing(
          looks: looks, hasImagePath: true, favorite: _look('l2', order: 1),
        ), ['l2', kPortraitFaceId, 'l1'],
      );
      // A favourite EXPRESSION joins at slot 0, so it stays reachable and default.
      expect(
        buildFaceRing(
          looks: looks, hasImagePath: true, favorite: _expr('joy1', 'joy'),
        ), ['joy1', kPortraitFaceId, 'l1', 'l2'],
      );

      // A single look with and without the portrait.
      expect(
        buildFaceRing(
          looks: [_look('only')], hasImagePath: true, favorite: null,
        ), [kPortraitFaceId, 'only'],
      );
      expect(
        buildFaceRing(
          looks: [_look('only')], hasImagePath: false, favorite: null,
        ), ['only'],
      );
    });
  });

  group('resolveFaceDisplay (plain-chat face resolution)', () {
    final looks = [_look('l1', order: 0), _look('l2', order: 1)];
    final ring = buildFaceRing(
      looks: looks, hasImagePath: true, favorite: null,
    );
    // ring == [portrait, l1, l2]

    test(
      'a valid selection resolves, and anything else falls back to the ring default', () {
        final d = resolveFaceDisplay(
          ring: ring, allImages: looks, selectedFaceId: 'l2',
        );
        expect(d.image?.id, 'l2');
        expect(d.position, 3);
        expect(d.total, 3);
        expect(d.showChevrons, isTrue);

        // The portrait sentinel means "no image", so the caller shows imagePath.
        final portrait = resolveFaceDisplay(
          ring: ring, allImages: looks, selectedFaceId: kPortraitFaceId,
        );
        expect(portrait.image, isNull);
        expect(portrait.position, 1);

        // A stale id falls back to ring.first rather than going blank.
        final stale = resolveFaceDisplay(
          ring: ring, allImages: looks, selectedFaceId: 'deleted-id',
        );
        expect(stale.image, isNull); // ring.first is the portrait
        expect(stale.position, 1);

        // A starred expression resolves too.
        final joy = _expr('joy1', 'joy');
        final exprRing = buildFaceRing(
          looks: looks, hasImagePath: true, favorite: joy,
        );
        final starred = resolveFaceDisplay(
          ring: exprRing, allImages: [joy, ...looks], selectedFaceId: null,
        );
        expect(starred.image?.id, 'joy1');
        expect(starred.position, 1);

        final empty = resolveFaceDisplay(ring: const [], allImages: looks);
        expect(empty, FaceDisplay.empty);
        expect(empty.showChevrons, isFalse);
      },
    );
  });

  group('decodeSelectedLooks / encodeSelectedLooks (per-chat map codec)', () {
    test(
      'the map round-trips, an empty map clears, and junk decodes to empty', () {
        const map = {'charA': 'look1', 'charB': 'look2'};
        expect(decodeSelectedLooks(encodeSelectedLooks(map)), map);
        // 1:1 is just a one-entry map.
        expect(decodeSelectedLooks(encodeSelectedLooks({'charA': 'look1'})), {
          'charA': 'look1',
        });
        // An empty map encodes to null, which clears the column.
        expect(encodeSelectedLooks(const {}), isNull);

        // Null, empty, garbage and non-map all decode to empty, never throw.
        expect(decodeSelectedLooks(null), isEmpty);
        expect(decodeSelectedLooks(''), isEmpty);
        expect(decodeSelectedLooks('not json at all'), isEmpty);
        expect(decodeSelectedLooks('["a","b"]'), isEmpty); // a list, not a map
        expect(decodeSelectedLooks('"bare-string"'), isEmpty);
        expect(decodeSelectedLooks('42'), isEmpty);

        // Malformed entries are dropped; only the clean one survives.
        expect(
          decodeSelectedLooks('{"charA":"look1","charB":5,"":"x","charC":""}'), {'charA': 'look1'},
        );
      },
    );
  });

  group('flipFace (chevron navigation over the face ring)', () {
    final ring = [kPortraitFaceId, 'a', 'b', 'c'];

    test('steps wrap both ways, and a stale id enters from the right end', () {
      expect(flipFace(ring, kPortraitFaceId, 1), 'a');
      expect(flipFace(ring, 'a', 1), 'b');
      expect(flipFace(ring, 'c', 1), kPortraitFaceId); // wrap forward
      expect(flipFace(ring, kPortraitFaceId, -1), 'c'); // wrap backward
      // You can always cycle back to the portrait sentinel.
      expect(flipFace(ring, 'a', -1), kPortraitFaceId);

      // A stale current id steps in from the appropriate end.
      expect(flipFace(ring, 'deleted', 1), kPortraitFaceId); // forward -> first
      expect(flipFace(ring, 'deleted', -1), 'c'); // backward -> last
      expect(flipFace(ring, null, 1), kPortraitFaceId);

      expect(flipFace(const [], 'x', 1), isNull);
    });
  });
}
