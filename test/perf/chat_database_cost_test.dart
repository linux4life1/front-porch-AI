// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:drift/drift.dart'
    show
        ApplyInterceptor,
        BatchedStatements,
        QueryExecutor,
        QueryInterceptor,
        Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/database/database.dart';

class _Writes extends QueryInterceptor {
  int calls = 0;
  @override
  Future<int> runUpdate(QueryExecutor e, String sql, List<Object?> args) {
    calls++;
    return super.runUpdate(e, sql, args);
  }

  @override
  Future<void> runBatched(QueryExecutor e, BatchedStatements statements) {
    calls++;
    return super.runBatched(e, statements);
  }
}

void main() {
  test('partial chat saves batch writes and preserve IDs, swipes and unloaded rows', () async {
    final writes = _Writes();
    final db = AppDatabase.forTesting(
      executor: NativeDatabase.memory().interceptWith(writes),
    );
    addTearDown(db.close);
    await db.insertSession(SessionsCompanion.insert(id: 's'));
    await db.insertMessages([
      for (var i = 0; i < 520; i++)
        MessagesCompanion.insert(
          id: 'm$i',
          sessionId: 's',
          position: i,
          sender: 'Wren',
          isUser: false,
          metadata: const Value('{"note":1}'),
        ),
    ]);
    writes.calls = 0;
    await db.upsertMessagesPreservingTail('s', [
      for (var i = 4; i < 516; i++)
        MessagesCompanion(
          position: Value(i),
          swipes: Value('["a","b$i"]'),
          swipeIndex: const Value(1),
        ),
      const MessagesCompanion(
        position: Value(4),
        swipes: Value('["a","last"]'),
      ),
      MessagesCompanion.insert(
        id: 'added',
        sessionId: 's',
        position: 520,
        sender: 'You',
        isUser: true,
      ),
    ]);
    final calls = writes.calls;
    // A late constraint failure must roll back earlier chunks too.
    await expectLater(
      db.upsertMessagesPreservingTail('s', [
        for (var i = 0; i < 510; i++)
          MessagesCompanion(
            position: Value(i),
            swipes: const Value('["temporary"]'),
          ),
        MessagesCompanion.insert(
          id: 'm1',
          sessionId: 's',
          position: 521,
          sender: 'You',
          isUser: true,
        ),
      ]),
      throwsA(
        predicate(
          (e) => e.toString().contains('UNIQUE constraint failed: messages.id'),
        ),
      ),
    );
    final rows = await db.getMessagesForSession('s');
    expect(rows, hasLength(521));
    expect(rows[4].swipes, '["a","last"]');
    expect(rows[515].id, 'm515');
    expect(rows[515].metadata, '{"note":1}');
    expect(rows[515].swipeIndex, 1);
    expect(rows[515].swipes, '["a","b515"]');
    expect(rows[3].swipes, '[]');
    expect(rows[516].swipes, '[]');
    expect(rows.last.id, 'added');
    expect(
      calls,
      lessThan(16),
      reason: 'Avoid a database round trip for every message.',
    );
  });

  test(
    'session summaries stop reading previews and models at the first match',
    () async {
      // Count actual row visits, independent of the speed of the CI host.
      var visits = 0;
      final db = AppDatabase.forTesting(
        executor: NativeDatabase.memory(
          setup: (sqlite) {
            sqlite.createFunction(
              functionName: 'visit',
              directOnly: false,
              function: (args) {
                visits++;
                return 1;
              },
            );
          },
        ),
      );
      addTearDown(db.close);
      for (final id in ['a', 'b']) {
        await db.insertSession(SessionsCompanion.insert(id: id));
        await db.insertMessages([
          for (var i = 0; i < 100; i++)
            MessagesCompanion.insert(
              id: '$id$i',
              sessionId: id,
              position: i * 2,
              sender: i == 99 ? 'System' : 'Wren',
              isUser: i.isOdd && i != 99,
              swipes: Value('["$i","second"]'),
              swipeIndex: const Value(1),
              deletedAt: Value(i == 0 || i == 98 ? DateTime.utc(2025) : null),
              swipeMetadata: Value(
                i == 96 && id == 'a'
                    ? 'bad json'
                    : '[{},{"generation":{"model_name":"$id$i"}}]',
              ),
              metadata: const Value(
                '{"generation":{"model_filename":"fallback"}}',
              ),
            ),
        ]);
      }
      await db.customStatement(
        'CREATE TEMP VIEW messages AS SELECT * FROM main.messages WHERE visit(position)',
      );
      const ids = ['a', 'b', 'missing'];
      final stats = await db.getSessionListStats(ids);
      expect(stats.keys, unorderedEquals(['a', 'b']));
      expect(stats['a'], (
        count: 98,
        userCount: 49,
        previewSwipes: '["2","second"]',
        previewIndex: 1,
      ));
      final statsVisits = visits;
      visits = 0;
      expect(await db.getSessionLastModels(ids), {'a': 'fallback', 'b': 'b96'});
      expect(
        visits,
        inInclusiveRange(2, 12),
        reason: 'Only the last few rows per session should be visited.',
      );
      expect(
        statsVisits,
        inInclusiveRange(196, 210),
        reason: 'Only the counts need a complete pass.',
      );
    },
  );
}
