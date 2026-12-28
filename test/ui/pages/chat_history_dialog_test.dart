// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/ui/pages/home/dialogs/chat_history_dialog.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'history bulk selection and confirmation in Midnight $brightness',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 760));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        var sessions = <Map<String, dynamic>>[
          {
            'id': 'a',
            'preview': 'Morning chat',
            'date': DateTime(2026, 12, 28),
            'message_count': 15,
            'is_current': true,
            'last_model': 'Local model',
          },
          {
            'id': 'b',
            'preview': 'Evening chat',
            'date': DateTime(2026, 12, 27),
            'message_count': 9,
          },
        ];
        final deleted = <List<String>>[];
        final pending = Completer<void>();
        var refuse = true;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build(
              palettes: AppThemeId.midnight.palettes,
              brightness: brightness,
              font: UiFont.inter,
              corners: UiCorners.standard,
            ),
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  child: const Text('Open history'),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => ChatHistoryDialog(
                      initialSessions: sessions,
                      loadSessions: () async => sessions,
                      onDelete: (ids) async {
                        deleted.add(ids);
                        if (refuse) {
                          refuse = false;
                          throw StateError('Wait for the current turn to finish before deleting this chat.');
                        }
                        await pending.future;
                        sessions = sessions
                            .where((s) => !ids.contains(s['id']))
                            .toList();
                      },
                      onNewChat: () async {},
                      onOpen: (_) async {},
                      onSaveMeta: (_, _, _) async {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open history'));
        await tester.pumpAndSettle();
        expect(find.text('Last recorded model: Local model'), findsOneWidget);
        expect(find.text('Current chat'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Select all'));
        await tester.pumpAndSettle();
        expect(find.text('2 selected'), findsOneWidget);
        await tester.tap(find.byType(Checkbox).last);
        await tester.pumpAndSettle();
        expect(find.text('1 selected'), findsOneWidget);

        await tester.tap(find.text('Delete selected'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(deleted, isEmpty);
        expect(find.text('1 selected'), findsOneWidget);

        await tester.tap(find.text('Delete selected'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(find.text('Wait for the current turn to finish before deleting this chat.'), findsOneWidget);
        expect(find.text('Morning chat'), findsOneWidget);
        expect(find.text('1 selected'), findsOneWidget);

        await tester.tap(find.text('Delete selected'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pump(const Duration(milliseconds: 350));
        expect(deleted, [
          ['a'],
          ['a'],
        ]);
        expect(
          tester
              .widget<TextButton>(find.widgetWithText(TextButton, 'Close'))
              .onPressed,
          isNull,
        );
        pending.complete();
        await tester.pumpAndSettle();
        expect(find.text('Morning chat'), findsNothing);
        expect(find.text('Evening chat'), findsOneWidget);
        expect(find.text('0 selected'), findsOneWidget);
      },
    );
  }

  testWidgets('in-chat transfer shortcuts share Manage Chats and preserve import/export behavior', (tester) async {
    final sessions = <Map<String, dynamic>>[
      {'id': 'a', 'preview': 'Saved chat', 'date': DateTime(2026), 'is_current': true, 'message_count': 1},
    ];
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var imports = 0;
    var exports = 0;
    final exportPending = Completer<void>();
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => Scaffold(
      body: TextButton(
        child: const Text('Open in-chat history'),
        onPressed: () => showDialog<void>(context: context, builder: (_) => ChatHistoryDialog(
          initialSessions: sessions,
          loadSessions: () async => sessions,
          onOpen: (_) async {},
          onNewChat: () async {},
          onDelete: (_) async {},
          onSaveMeta: (_, _, _) async {},
          onExport: () async { exports++; await exportPending.future; },
          onImport: () async { imports++; return true; },
        )),
      ),
    ))));
    await tester.tap(find.text('Open in-chat history'));
    await tester.pumpAndSettle();
    expect(find.text('Import Chat'), findsOneWidget);
    expect(find.text('Export Chat'), findsOneWidget);
    await tester.tap(find.text('Export Chat'));
    await tester.pump();
    expect(exports, 1);
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Close')).onPressed, isNull);
    expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Import Chat')).onPressed, isNull);
    exportPending.complete();
    await tester.pumpAndSettle();
    expect(find.text('Saved chat'), findsOneWidget);
    await tester.tap(find.text('Import Chat'));
    await tester.pumpAndSettle();
    expect(imports, 1);
    expect(find.text('Saved chat'), findsNothing);
  });

}
