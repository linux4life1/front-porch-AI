// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/chat/archive_search.dart';
import 'package:front_porch_ai/ui/pages/home/dialogs/archive_search_dialog.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

void main() {
  testWidgets('archive dialog searches across owners, filters, and returns the exact saved hit', (tester) async {
    final db = AppDatabase.forTesting(sameIsolate: true);
    addTearDown(() => tester.runAsync(db.close));
    await tester.runAsync(() async {
      for (final (id, name) in [('a', 'Luna'), ('b', 'Sol')]) {
        await db.into(db.characters).insert(CharactersCompanion.insert(id: id, name: name));
        await db.into(db.sessions).insert(SessionsCompanion.insert(id: '$id-session', characterId: Value(id), name: Value('$name journal')));
        await db
            .into(db.messages)
            .insert(
              MessagesCompanion.insert(
                id: '$id-message',
                sessionId: '$id-session',
                position: 0,
                sender: name,
                isUser: false,
                swipes: Value(jsonEncode(['A silver key belongs to $name.'])),
              ),
            );
      }
    });
    ArchiveSearchHit? opened;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(palettes: AppThemeId.midnight.palettes, brightness: Brightness.dark, font: UiFont.inter, corners: UiCorners.standard),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => opened = await showArchiveSearchDialog(context, ArchiveSearch(db)),
              child: const Text('Search chats'),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('Search chats'));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(ArchiveSearchDialog), findsOneWidget);
    expect(find.text('All chats'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'silver key');
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text('Search'));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('2 messages found'), findsOneWidget);
    expect(find.text('Luna · Luna journal'), findsOneWidget);
    expect(find.text('Sol · Sol journal'), findsOneWidget);

    await tester.tap(find.text('All chats'));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.text('Luna · Character').last);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.runAsync(() async {
      await tester.tap(find.text('Search'));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('1 message found'), findsOneWidget);
    expect(find.text('Sol · Sol journal'), findsNothing);
    await tester.runAsync(() async {
      await tester.tap(find.text('Luna · Luna journal'));
      await tester.pump(const Duration(milliseconds: 350));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(opened?.messageId, 'a-message');
    expect(opened?.sessionId, 'a-session');
  });

  testWidgets('archive dialog disables empty and oversized search terms and shows an empty result', (tester) async {
    final db = AppDatabase.forTesting(sameIsolate: true);
    addTearDown(() => tester.runAsync(db.close));
    await tester.runAsync(() async {
      await db.into(db.characters).insert(CharactersCompanion.insert(id: 'ana', name: 'Ana'));
    });
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(palettes: AppThemeId.midnight.palettes, brightness: Brightness.dark, font: UiFont.inter, corners: UiCorners.standard),
          home: Scaffold(body: ArchiveSearchDialog(archive: ArchiveSearch(db))),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    final searchButton = find.widgetWithText(FilledButton, 'Search');
    expect(tester.widget<FilledButton>(searchButton).onPressed, isNull);
    await tester.enterText(find.byType(TextField).first, 'x' * (archiveQueryLimit + 1));
    await tester.pump();
    expect(find.text('Enter at most $archiveQueryLimit characters.'), findsOneWidget);
    expect(tester.widget<FilledButton>(searchButton).onPressed, isNull);
    await tester.enterText(find.byType(TextField).first, 'unmatched phrase');
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(searchButton);
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('0 messages found'), findsOneWidget);
    expect(find.text('No matching messages.'), findsOneWidget);
  });
}
