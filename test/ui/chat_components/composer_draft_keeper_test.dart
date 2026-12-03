// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:drift/drift.dart' hide isNull;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/ui/chat_components/chat_components.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppDatabase db;
  const owner = 'composer_draft.nina.png';

  Future<void> insertSession(String id) =>
      db.into(db.sessions).insert(SessionsCompanion.insert(id: id, characterId: const Value('nina')));

  setUp(() async {
    db = AppDatabase.forTesting(sameIsolate: true);
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    await Future<void>.delayed(Duration.zero);
    await db.close();
  });

  Widget host(TextEditingController controller, String? sessionId, {bool fresh = false}) {
    return Provider<AppDatabase>.value(
      value: db,
      child: MaterialApp(
        home: Scaffold(
          body: ComposerDraftKeeper(
            sessionId: sessionId,
            draftOwner: owner,
            fresh: fresh,
            controller: controller,
            child: TextField(controller: controller),
          ),
        ),
      ),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    await tester.pump();
    await tester.pump();
  }

  testWidgets('a half-typed line comes back after the page dies', (tester) async {
    await insertSession('1000');
    final controller = TextEditingController();

    await tester.pumpWidget(host(controller, '1000'));
    await tester.enterText(find.byType(TextField), 'half a thought');
    await settle(tester);
    expect(await db.getComposerDraft('1000'), 'half a thought');

    await tester.pumpWidget(const SizedBox());

    final reopened = TextEditingController();
    await tester.pumpWidget(host(reopened, '1000'));
    await settle(tester);
    expect(reopened.text, 'half a thought');
    expect(controller.text, 'half a thought');
  });

  testWidgets('a send clears the draft so it cannot haunt the reopen', (tester) async {
    await insertSession('1100');
    final controller = TextEditingController();
    await tester.pumpWidget(host(controller, '1100'));
    await tester.enterText(find.byType(TextField), 'sent line');
    await settle(tester);
    expect(await db.getComposerDraft('1100'), 'sent line');

    controller.clear();
    await settle(tester);
    expect(await db.getComposerDraft('1100'), isNull);

    final reopened = TextEditingController();
    await tester.pumpWidget(host(reopened, '1100'));
    await settle(tester);
    expect(reopened.text, isEmpty);
  });

  testWidgets('an in-page switch files the old line and takes the new one', (tester) async {
    await insertSession('2000');
    await insertSession('2001');
    await db.setComposerDraft('2001', 'B was waiting');
    final controller = TextEditingController();
    await tester.pumpWidget(host(controller, '2000'));
    await tester.enterText(find.byType(TextField), 'A is typing');
    await settle(tester);

    await tester.pumpWidget(host(controller, '2001'));
    await settle(tester);
    expect(controller.text, 'B was waiting');
    expect(await db.getComposerDraft('2000'), 'A is typing');

    await tester.pumpWidget(host(controller, '2000'));
    await settle(tester);
    expect(controller.text, 'A is typing');
  });

  testWidgets('a never-sent new chat rides the owner mailbox', (tester) async {
    final controller = TextEditingController();
    await tester.pumpWidget(host(controller, '9999', fresh: true));
    await tester.enterText(find.byType(TextField), 'a first hello');
    await settle(tester);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(owner), 'a first hello');
    expect(await db.getComposerDraft('9999'), isNull);

    final reopened = TextEditingController();
    await tester.pumpWidget(host(reopened, '9998', fresh: true));
    await settle(tester);
    expect(reopened.text, 'a first hello');
  });

  testWidgets('a fresh chat with a materialized row still rides the mailbox — '
      'and the first send moves it without a ghost', (tester) async {
    await insertSession('3000');
    final controller = TextEditingController();
    await tester.pumpWidget(host(controller, '3000', fresh: true));
    await tester.enterText(find.byType(TextField), 'half a hello');
    await settle(tester);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(owner), 'half a hello');
    expect(await db.getComposerDraft('3000'), isNull);

    controller.clear();
    await tester.pumpWidget(host(controller, '3000', fresh: false));
    await settle(tester);
    expect(prefs.getString(owner), isNull);
    expect(await db.getComposerDraft('3000'), isNull);

    final reopened = TextEditingController();
    await tester.pumpWidget(host(reopened, '3000', fresh: false));
    await settle(tester);
    expect(reopened.text, isEmpty);
  });
}
