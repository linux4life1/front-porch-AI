// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/card_mode.dart';
import 'package:front_porch_ai/services/character_store/bulk_card_type.dart';
import 'package:front_porch_ai/ui/pages/home/home_actions/home_bulk_card_type.dart';
import 'package:front_porch_ai/ui/widgets/warm_dialog.dart';

import '../../helpers/double_tap.dart';

void main() {
  testWidgets(
    'confirm once, show hidden picks and keep a partial selection for retry',
    (tester) async {
      final writes = <CardMode>[];
      final pending = Completer<List<TypeChangeResult>>();
      var cleared = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showWarmDialogOf<void>(
                context,
                barrierDismissible: false,
                builder: (_) => BulkCardTypeDialog(
                  cards: 2,
                  members: 2,
                  hidden: 1,
                  apply: (type, progress) {
                    writes.add(type);
                    progress(2);
                    return pending.future;
                  },
                  onComplete: () => cleared = true,
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      Future<void> open() async {
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
      }

      await open();
      expect(
        find.text('2 library cards and 2 private group members'),
        findsOneWidget,
      );
      expect(find.textContaining('Includes 1 hidden'), findsOneWidget);
      await tester.tap(find.text('Change type'));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(writes, isEmpty);
      expect(cleared, isFalse);

      await open();
      await tester.tap(find.byType(DropdownButtonFormField<CardMode>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scenario').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('Player mode'), findsOneWidget);
      await doubleTapNoFrame(tester, find.text('Change to Scenario'));
      await tester.pumpAndSettle();
      expect(writes, [CardMode.scenario]);
      expect(find.textContaining('2 of 4'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(BulkCardTypeDialog), findsOneWidget);
      pending.complete([
        (status: TypeChange.changed, name: 'Port'),
        (status: TypeChange.unchanged, name: 'Ferry'),
        (status: TypeChange.failed, name: 'Crew / Pilot'),
        (status: TypeChange.unsupported, name: 'Crew / Guide'),
      ]);
      await tester.pumpAndSettle();
      expect(
        find.text('1 changed to Scenario · 1 already Scenario · 2 skipped'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Crew / Pilot — could not read or save'),
        findsOneWidget,
      );
      expect(find.textContaining('Crew / Guide — unsupported'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(cleared, isFalse);
      expect(find.byType(BulkCardTypeDialog), findsNothing);
    },
  );

  testWidgets(
    'a group-only Bot conversion clears the selection after success',
    (tester) async {
      final writes = <CardMode>[];
      var completed = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: BulkCardTypeDialog(
            cards: 0,
            members: 2,
            hidden: 0,
            apply: (type, progress) async {
              writes.add(type);
              return [
                (status: TypeChange.changed, name: 'Guide'),
                (status: TypeChange.unchanged, name: 'Porter'),
              ];
            },
            onComplete: () => completed++,
          ),
        ),
      );
      expect(find.text('2 private group members'), findsOneWidget);
      expect(find.textContaining('library card'), findsNothing);
      await tester.tap(find.byType(DropdownButtonFormField<CardMode>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bot').last);
      await tester.pumpAndSettle();
      await doubleTapNoFrame(tester, find.text('Change to Bot'));
      await tester.pumpAndSettle();
      expect(writes, [CardMode.bot]);
      expect(completed, 1);
      expect(
        find.text('1 changed to Bot · 1 already Bot · 0 skipped'),
        findsOneWidget,
      );
    },
  );
}
