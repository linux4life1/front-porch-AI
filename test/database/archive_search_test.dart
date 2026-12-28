// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/chat/archive_search.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late ArchiveSearch archive;

  setUp(() async {
    db = AppDatabase.forTesting(sameIsolate: true);
    archive = ArchiveSearch(db);
    await db.into(db.characters).insert(CharactersCompanion.insert(id: 'c1', name: 'Same Name'));
    await db.into(db.characters).insert(CharactersCompanion.insert(id: 'c2', name: 'Same Name'));
    await db.into(db.groups).insert(GroupsCompanion.insert(id: 'g1', name: 'Friends'));
    await db.into(db.sessions).insert(SessionsCompanion.insert(id: 's1', characterId: const Value('c1'), name: const Value('Sunrise')));
    await db.into(db.sessions).insert(SessionsCompanion.insert(id: 's2', characterId: const Value('c2')));
    await db.into(db.sessions).insert(SessionsCompanion.insert(id: 's3', groupId: const Value('g1')));
  });

  tearDown(() async => db.close());

  Future<void> insert(
    String id,
    String session,
    int position,
    List<String> swipes, {
    int index = 0,
    String sender = 'Guest',
    bool deleted = false,
    Map<String, dynamic>? metadata,
    List<Map<String, dynamic>?>? swipeMetadata,
  }) => db
      .into(db.messages)
      .insert(
        MessagesCompanion.insert(
          id: id,
          sessionId: session,
          position: position,
          sender: sender,
          isUser: false,
          swipes: Value(jsonEncode(swipes)),
          swipeIndex: Value(index),
          deletedAt: Value(deleted ? DateTime.utc(2026) : null),
          metadata: Value(metadata == null ? null : jsonEncode(metadata)),
          swipeMetadata: Value(swipeMetadata == null ? null : jsonEncode(swipeMetadata)),
        ),
      );

  test('literal text search reads visible active swipes, all conversations and owner IDs', () async {
    await insert('a', 's1', 0, ['old wrong phrase', '<think>secret phrase</think>We found a SILVER KEY.'], index: 1);
    await insert('b', 's2', 0, ['A silver key on the mantle']);
    await insert('c', 's3', 0, ['a silver key in the garden'], sender: 'Guest');
    await insert('d', 's3', 1, ['a silver key deleted'], deleted: true);
    await insert(
      'e',
      's3',
      2,
      ['a silver key status'],
      swipeMetadata: [
        {'is_status_banner': true},
      ],
    );
    await insert('f', 's1', 1, ['The price is 10%_off.']);
    final owners = await archive.owners();
    expect(owners.map((o) => o.key), unorderedEquals(['character:c1', 'character:c2', 'group:g1']));
    final all = await archive.search('silver key');
    expect(all.hits.map((h) => h.messageId), ['c', 'b', 'a']);
    expect(all.hits.first.owner.name, 'Friends');
    expect(all.hits.first.sender, 'Guest');
    expect(all.hits.last.sessionName, 'Sunrise');
    expect(all.hits.last.snippet, isNot(contains('secret')));
    expect((await archive.search('secret phrase')).hits, isEmpty);
    expect((await archive.search('old wrong phrase')).hits, isEmpty);
    expect((await archive.search('10%_off')).hits.single.messageId, 'f');
    expect((await archive.search('silver key', ownerKind: 'character', ownerId: 'c1')).hits.single.messageId, 'a');
    expect((await archive.search('silver key', ownerKind: 'group', ownerId: 'g1')).hits.single.messageId, 'c');
  });

  test('keyset results page resumes without duplicates; opening rechecks message identity', () async {
    for (var i = 0; i < 45; i++) {
      await insert('p$i', 's1', i, ['Résumé $i']);
    }
    final page = await archive.search('RÉSUMÉ');
    expect(page.hits, hasLength(archivePageSize));
    expect(page.nextCursor, isNotNull);
    final remaining = await archive.search('RÉSUMÉ', before: page.nextCursor);
    expect(remaining.hits, hasLength(5));
    expect(remaining.nextCursor, isNull);
    expect({...page.hits.map((h) => h.messageId), ...remaining.hits.map((h) => h.messageId)}, hasLength(45));
    final hit = page.hits.first;
    expect(hit.messageId, 'p44');
    expect(await archive.liveIndex(hit), 44);
    await (db.delete(db.messages)..where((m) => m.id.equals('p0'))).go();
    expect(await archive.liveIndex(hit), 43);
    await (db.delete(db.messages)..where((m) => m.id.equals('p44'))).go();
    expect(await archive.liveIndex(hit), isNull);
  });

  test('deleted owners and sessions are not returned and long queries are bounded', () async {
    await insert('old', 's1', 0, ['lost treasure']);
    await db
        .into(db.sessions)
        .insert(SessionsCompanion.insert(id: 'gone-session', characterId: const Value('c2'), deletedAt: Value(DateTime.utc(2026))));
    await insert('gone', 'gone-session', 0, ['lost treasure']);
    await db.into(db.characters).insert(CharactersCompanion.insert(id: 'gone-char', name: 'Deleted', deletedAt: Value(DateTime.utc(2026))));
    await db.into(db.sessions).insert(SessionsCompanion.insert(id: 'orphan', characterId: const Value('gone-char')));
    await insert('orphan-row', 'orphan', 0, ['lost treasure']);
    final matches = await archive.search('lost treasure');
    expect(matches.hits.map((h) => h.messageId), ['old']);
    expect(matches.nextCursor, isNull);
    await expectLater(archive.search(' '), throwsArgumentError);
    await expectLater(archive.search(List.filled(archiveQueryLimit + 1, 'x').join()), throwsArgumentError);
    await expectLater(archive.search('treasure', ownerKind: 'unknown', ownerId: 'c1'), throwsArgumentError);
  });
}
