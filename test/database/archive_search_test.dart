// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/chat/archive_search.dart';
import 'package:front_porch_ai/services/chat/archive_search_matcher.dart';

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

  Future<void> seedSparseArchive() async {
    await db.batch((batch) {
      batch.insertAll(db.messages, [
        for (var i = 0; i < 4200; i++)
          MessagesCompanion.insert(
            id: 'archive-$i',
            sessionId: 's1',
            position: i,
            sender: 'Archivist',
            isUser: false,
            swipes: Value(
              jsonEncode([
                i == 0
                    ? 'rarelantern needle'
                    : (i < 45 || i == 4199)
                    ? 'needle'
                    : 'A quiet turn.',
              ]),
            ),
          ),
      ]);
    });
  }

  test('one search finds a rare match beyond the first bounded chunk, and exhausts an absent phrase', () async {
    await seedSparseArchive();
    final rare = <ArchiveSearchPage>[];
    await archive.scanPage('rarelantern', isActive: () => true, onChunk: rare.add);
    expect(rare.length, greaterThan(1));
    expect(rare.first.hits, isEmpty);
    expect(rare.first.scanned, 4096);
    expect(rare.first.nextCursor, isNotNull);
    expect(rare.expand((chunk) => chunk.hits).map((h) => h.messageId), ['archive-0']);
    expect(rare.last.nextCursor, isNull);
    expect(rare.fold<int>(0, (sum, chunk) => sum + chunk.scanned), 4200);
    final absent = <ArchiveSearchPage>[];
    await archive.scanPage('not present', isActive: () => true, onChunk: absent.add);
    expect(absent.length, greaterThan(1));
    expect(absent.expand((chunk) => chunk.hits), isEmpty);
    expect(absent.last.nextCursor, isNull);
    expect(absent.fold<int>(0, (sum, chunk) => sum + chunk.scanned), 4200);
  });

  test('automatic chunks fill exactly one result page, preserve cursor order and stop on cancellation', () async {
    await seedSparseArchive();
    final first = <ArchiveSearchPage>[];
    await archive.scanPage('needle', isActive: () => true, onChunk: first.add);
    expect(first.length, greaterThan(1));
    expect(first.first.hits.map((h) => h.messageId), ['archive-4199']);
    final firstIds = first.expand((chunk) => chunk.hits).map((h) => h.messageId).toList();
    expect(firstIds, ['archive-4199', for (var i = 44; i >= 6; i--) 'archive-$i']);
    expect(first.last.nextCursor, isNotNull);
    final next = <ArchiveSearchPage>[];
    await archive.scanPage('needle', before: first.last.nextCursor, isActive: () => true, onChunk: next.add);
    final allIds = [...firstIds, ...next.expand((chunk) => chunk.hits).map((h) => h.messageId)];
    expect(allIds, ['archive-4199', for (var i = 44; i >= 0; i--) 'archive-$i']);
    expect(allIds.toSet(), hasLength(46));
    expect(next.last.nextCursor, isNull);

    var active = true;
    final stopped = <ArchiveSearchPage>[];
    await archive.scanPage(
      'rarelantern',
      isActive: () => active,
      onChunk: (chunk) {
        stopped.add(chunk);
        active = false;
      },
    );
    expect(stopped, hasLength(1));
    expect(stopped.single.nextCursor, isNotNull);
    final resumed = <ArchiveSearchPage>[];
    await archive.scanPage('rarelantern', before: stopped.single.nextCursor, isActive: () => true, onChunk: resumed.add);
    expect(resumed.expand((chunk) => chunk.hits).map((h) => h.messageId), ['archive-0']);
    expect(resumed.last.nextCursor, isNull);
  });

  test('snippet highlights literal case-insensitive text without changing accessible text', () {
    const snippet = 'A+b? <tag> A+B? and a b.';
    final parts = archiveSnippetParts(snippet, 'a+b?');
    expect(parts.where((p) => p.matched).map((p) => p.text), ['A+b?', 'A+B?']);
    expect(parts.map((p) => p.text).join(), snippet);
    final normalized = archiveSnippetParts('the silver key lies here', 'SILVER  KEY');
    expect(normalized.where((p) => p.matched).single.text, 'silver key');
    expect(archiveSnippetParts('plain', '[.*]'), [(text: 'plain', matched: false)]);
  });

  test('two-worker matching preserves serial excerpt order, cursor and limits across sparse chunks', () async {
    await seedSparseArchive();
    final serial = ArchiveSearch(db, workerCount: 0);
    final parallel = ArchiveSearch(db, workerCount: 2);
    for (final query in ['needle', 'rarelantern', 'absent string']) {
      final a = <ArchiveSearchPage>[];
      final b = <ArchiveSearchPage>[];
      await serial.scanPage(query, isActive: () => true, onChunk: a.add);
      await parallel.scanPage(query, isActive: () => true, onChunk: b.add);
      expect(b.map((page) => page.toJson()).toList(), a.map((page) => page.toJson()).toList());
      expect(b.fold<int>(0, (sum, page) => sum + page.scanned), a.fold<int>(0, (sum, page) => sum + page.scanned));
    }
  });

  test('worker pool is exclusive, returns input order including malformed rows, and releases the lease', () async {
    final pool = await ArchiveMatcherPool.acquire(2);
    expect(pool, isNotNull);
    addTearDown(pool!.close);
    expect(await ArchiveMatcherPool.acquire(2), isNull);
    const malformed = ('not JSON', 0, null, null, 'Ana', false);
    const visible = ('["A Needle"]', 0, null, null, 'Ana', false);
    const alternate = ('["needle","selected text"]', 1, null, null, 'Ana', false);
    expect(await pool.match('needle', [visible, malformed, alternate, visible]), ['A Needle', null, null, 'A Needle']);
    pool.close();
    final next = await ArchiveMatcherPool.acquire(2);
    expect(next, isNotNull);
    next!.close();
  });
}
