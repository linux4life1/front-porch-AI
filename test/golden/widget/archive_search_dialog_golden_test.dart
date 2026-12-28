// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

@Tags(['golden'])
@TestOn('linux')
library;

import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/chat/archive_search.dart';
import 'package:front_porch_ai/ui/pages/home/dialogs/archive_search_dialog.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

import '../support/golden_app.dart';

const _themes = <GoldenTheme>[...defaultGoldenThemes, (theme: AppThemeId.midnight, brightness: Brightness.dark)];

/// A stable snapshot of the real query against synthetic persisted messages.
/// No real archive is opened. The production dialog renders exactly the same
/// result types as its actual local DB, without asynchronous I/O during capture.
class _FixtureArchive extends ArchiveSearch {
  _FixtureArchive(super.db, this.fixtureOwners, this.fixturePage);
  final List<ArchiveSearchOwner> fixtureOwners;
  final ArchiveSearchPage fixturePage;

  @override
  Future<List<ArchiveSearchOwner>> owners() async => fixtureOwners;

  @override
  Future<ArchiveSearchPage> search(String rawQuery, {String? ownerKind, String? ownerId, int? before, int limit = archivePageSize}) async =>
      fixturePage;
}

Future<_FixtureArchive> _fixture(WidgetTester tester) async {
  final db = AppDatabase.forTesting(sameIsolate: true);
  addTearDown(() => tester.runAsync(db.close));
  return (await tester.runAsync(() async {
    await db.into(db.characters).insert(CharactersCompanion.insert(id: 'ana', name: 'Ana'));
    await db.into(db.groups).insert(GroupsCompanion.insert(id: 'harbor', name: 'Harbor friends'));
    final date = Value(DateTime.utc(2026, 6, 30, 12));
    await db
        .into(db.sessions)
        .insert(SessionsCompanion.insert(id: 'quiet', characterId: const Value('ana'), name: const Value('Quiet porch'), createdAt: date));
    await db
        .into(db.sessions)
        .insert(SessionsCompanion.insert(id: 'light', groupId: const Value('harbor'), name: const Value('Lighthouse'), createdAt: date));
    for (final (id, session, sender, message) in [
      ('one', 'quiet', 'Ana', 'There is a silver key beneath the old mat.'),
      ('two', 'light', 'Mara', 'I found a silver key near the lighthouse door.'),
    ]) {
      await db
          .into(db.messages)
          .insert(
            MessagesCompanion.insert(id: id, sessionId: session, position: 0, sender: sender, isUser: false, swipes: Value(jsonEncode([message]))),
          );
    }
    final archive = ArchiveSearch(db);
    return _FixtureArchive(db, await archive.owners(), await archive.search('silver key'));
  }))!;
}

void main() {
  testWidgets('ArchiveSearchDialog — initial all-chat scope', (tester) async {
    final fixture = await _fixture(tester);
    await expectThemedGoldens(
      tester,
      childBuilder: () => ArchiveSearchDialog(key: UniqueKey(), archive: fixture),
      group: 'archive_search',
      name: 'initial',
      surface: const Size(850, 720),
      themes: _themes,
      afterPump: (t) async {
        await t.pumpAndSettle();
        expect(find.text('All chats'), findsOneWidget);
        expect(find.text('Enter a keyword or phrase to search saved chats.'), findsOneWidget);
      },
    );
    expect(find.byType(ArchiveSearchDialog), findsOneWidget);
    expect(find.text('Search chats'), findsOneWidget);
  });

  testWidgets('ArchiveSearchDialog — populated character and group matches', (tester) async {
    final fixture = await _fixture(tester);
    await expectThemedGoldens(
      tester,
      childBuilder: () => ArchiveSearchDialog(key: UniqueKey(), archive: fixture),
      group: 'archive_search',
      name: 'results',
      surface: const Size(850, 720),
      themes: _themes,
      settle: false,
      afterPump: (t) async {
        await t.enterText(find.byType(TextField).first, 'silver key');
        await t.pump();
        await t.tap(find.text('Search'));
        // Unfocus to remove cursor blink from the snapshot.
        FocusManager.instance.primaryFocus?.unfocus();
        await t.pumpAndSettle();
        expect(find.text('2 messages found'), findsOneWidget);
        expect(find.text('Ana · Quiet porch'), findsOneWidget);
        expect(find.text('Harbor friends · Lighthouse'), findsOneWidget);
      },
    );
    expect(find.byType(ArchiveSearchDialog), findsOneWidget);
    expect(find.textContaining('Mara: I found a silver key'), findsOneWidget);
  });
}
