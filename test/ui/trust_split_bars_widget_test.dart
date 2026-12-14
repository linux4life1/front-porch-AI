// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/chat_components/sidebar/character_state/character_state.dart';
import 'package:front_porch_ai/ui/settings/tabs/porch_life_engine_card.dart';
import 'package:front_porch_ai/ui/settings/widgets/widgets.dart' show FeatureRow;
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart' show RealismProgressRow;

import '../golden/support/creator_test_support.dart' show setupPathProviderMock;
import '../golden/support/golden_app.dart' show pumpGolden;
import '../helpers/chat_db_teardown.dart';
import '../helpers/chat_service_harness.dart';

void main() {
  setupPathProviderMock();

  testWidgets('Porch Life Classic Trust switches Character State back to the Rawhide bar', (tester) async {
    SharedPreferences.setMockInitialValues({'realism_default': true, 'update_auto_check': false});
    late AppDatabase db;
    late StorageService storage;
    late ChatService chat;
    await tester.runAsync(() async {
      db = AppDatabase.forTesting(sameIsolate: true);
      storage = StorageService();
      chat = buildTestChatService(db, storage, repository: CharacterRepository(db, storage));
      await storage.initialized;
      await chat.setActiveCharacter(CharacterCard(name: 'Ada', firstMessage: 'Evening.')..dbId = 'ada');
      await chat.setRealismEnabled(true);
      chat.relationshipService.loadScalars(affectionScore: 0, longTermScore: 0, trustLevel: 95, longTermTrust: 450);
    });
    addTearDown(() => tester.runAsync(() => disposeChatThenCloseDb(chat, db)));

    final capture = GlobalKey();
    for (final brightness in Brightness.values) {
      await pumpGolden(
        tester,
        RepaintBoundary(
          key: capture,
          child: MultiProvider(
            providers: [
              ChangeNotifierProvider<StorageService>.value(value: storage),
              ChangeNotifierProvider<ChatService>.value(value: chat),
            ],
            child: Consumer<StorageService>(
              builder: (context, storage, _) => Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(width: 550, child: PorchLifeEngineCard(engineOn: true, storage: storage)),
                  const SizedBox(width: 20),
                  SizedBox(width: 340, child: CharacterStateGroup(chat: chat, isGroup: false, initiallyExpanded: true)),
                ],
              ),
            ),
          ),
        ),
        brightness: brightness,
        surface: brightness == Brightness.dark ? const Size(1440, 900) : const Size(1920, 1080),
        settle: false,
        theme: AppThemeId.midnight,
      );
      final row = find.widgetWithText(FeatureRow, 'Classic Trust');
      final needs = find.widgetWithText(FeatureRow, 'Needs');
      final toggle = find.descendant(of: row, matching: find.byType(Switch));
      final classic = find.byWidgetPredicate((w) => w is RealismProgressRow && w.label == 'Trust');
      final split = find.byWidgetPredicate((w) => w is RealismProgressRow && w.label == 'Long-Term Trust');
      expect(tester.getTopLeft(row).dy, lessThan(tester.getTopLeft(needs).dy));
      expect(tester.widget<Switch>(toggle).value, false);
      expect(split, findsOneWidget);
      await tester.tap(toggle);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 280));
      expect(tester.widget<Switch>(toggle).value, true);
      expect(split, findsNothing);
      final trust = tester.widget<RealismProgressRow>(classic);
      expect(trust.tierName, 'Deeply Trusting');
      expect(trust.maxValue, 100);
      expect(trust.progress, closeTo(25 / 30, 0.0001));
      expect(trust.tooltip, 'Deeply Trusting · Rung 5 of 5\nHighest rung reached');

      final output = Platform.environment['FPAI_CLASSIC_TRUST_SCREENSHOTS'];
      if (output != null) {
        final render = tester.renderObject<RenderRepaintBoundary>(find.byKey(capture));
        await tester.runAsync(() async {
          final image = await render.toImage();
          final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          await File(p.join(output, 'classic-trust-desktop-${brightness.name}.png')).writeAsBytes(bytes.buffer.asUint8List());
          image.dispose();
        });
      }

      await tester.tap(toggle);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 280));
      expect(classic, findsNothing);
      expect(tester.widget<RealismProgressRow>(split).value, 450);
    }
  });

  for (final group in [false, true]) {
    final mode = group ? 'group' : 'solo';
    testWidgets('Character State shows the selected character’s trust values in $mode', (tester) async {
      SharedPreferences.setMockInitialValues({'realism_default': true, 'update_auto_check': false});
      late AppDatabase db;
      late StorageService storage;
      late ChatService chat;
      final member = await tester.runAsync(() async {
        db = AppDatabase.forTesting(sameIsolate: true);
        storage = StorageService();
        chat = buildTestChatService(db, storage, repository: CharacterRepository(db, storage));
        await storage.initialized;
        if (group) {
          await db.insertGroup(GroupsCompanion.insert(id: 'trust-review', name: 'The Porch'));
          for (final name in ['Ada', 'Ben']) {
            await db.insertGroupMember(
              GroupMembersCompanion.insert(
                id: name.toLowerCase(),
                groupId: 'trust-review',
                name: name,
                frontPorchExtensions: const Value('{"realism_engine":{"realism_enabled":true}}'),
              ),
            );
          }
          await chat.setActiveGroup(
            GroupChat(id: 'trust-review', name: 'The Porch'),
            groupRepo: GroupChatRepository(storage, db),
          );
          await chat.setRealismEnabled(true);
          final selected = chat.groupCharacters.firstWhere((card) => card.name == 'Ada');
          chat.realism.groups.memberForWrite(chat.characterIdFor(selected))
            ..trust = -20
            ..longTermTrust = 450;
          return selected;
        }

        await chat.setActiveCharacter(CharacterCard(name: 'Ada', firstMessage: 'Evening.')..dbId = 'ada');
        await chat.setRealismEnabled(true);
        chat.relationshipService.loadScalars(
          affectionScore: 0,
          longTermScore: 0,
          trustLevel: -20,
          longTermTrust: 450,
        );
        return null;
      });

      addTearDown(() => tester.runAsync(() => disposeChatThenCloseDb(chat, db)));
      final boundary = GlobalKey();
      for (final brightness in Brightness.values) {
        await pumpGolden(
          tester,
          Align(
            alignment: Alignment.topRight,
            child: RepaintBoundary(
              key: boundary,
              child: SizedBox(
                width: 340,
                child: MultiProvider(
                  providers: [
                    ChangeNotifierProvider<StorageService>.value(value: storage),
                    ChangeNotifierProvider<ChatService>.value(value: chat),
                  ],
                  child: CharacterStateGroup(chat: chat, isGroup: group, member: member, initiallyExpanded: true),
                ),
              ),
            ),
          ),
          brightness: brightness,
          surface: brightness == Brightness.dark ? const Size(1440, 900) : const Size(1920, 1080),
          settle: false,
          theme: AppThemeId.midnight,
        );

        final short = find.byWidgetPredicate((widget) => widget is RealismProgressRow && widget.label == 'Short-Term Trust');
        final long = find.byWidgetPredicate((widget) => widget is RealismProgressRow && widget.label == 'Long-Term Trust');
        final shortRow = tester.widget<RealismProgressRow>(short);
        final longRow = tester.widget<RealismProgressRow>(long);
        expect(tester.getTopLeft(short).dy, lessThan(tester.getTopLeft(long).dy));
        expect(shortRow.value, -20);
        expect(shortRow.valueLabel, '5/15');
        expect(shortRow.progress, closeTo(1 / 3, 0.0001));
        expect(longRow.value, 450);
        expect(longRow.tierName, 'Trusted');
        expect(longRow.progress, closeTo(2 / 7, 0.0001));
        expect(shortRow.tooltip, contains('Guarded · 2 rungs below Neutral'));
        expect(shortRow.tooltip, contains('6 points toward Cautious'));
        expect(longRow.tooltip, contains('125 points to Confidant'));
        final bond = find.byWidgetPredicate((widget) => widget is RealismProgressRow && widget.label == 'Short-Term Bond');
        expect(tester.widget<RealismProgressRow>(bond).tooltip, contains('5 points to Cordial'));

        final mouse = await tester.createGesture(kind: ui.PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        await mouse.moveTo(tester.getBottomLeft(short) + const Offset(30, -4));
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pump(const Duration(milliseconds: 180));
        expect(find.text(shortRow.tooltip!), findsOneWidget);
        final detailsOutput = Platform.environment['FPAI_LADDER_SCREENSHOTS'];
        if (detailsOutput != null) {
          final panel = tester.getRect(find.byKey(boundary));
          final layer = tester.binding.renderViews.single.debugLayer! as OffsetLayer;
          await tester.runAsync(() async {
            final image = await layer.toImage(panel);
            final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
            await File(p.join(detailsOutput, 'ladder-desktop-$mode-${brightness.name}.png'))
                .writeAsBytes(bytes.buffer.asUint8List());
            image.dispose();
          });
        }
        await mouse.removePointer();
        await tester.pumpAndSettle();

        final output = Platform.environment['FPAI_TRUST_SCREENSHOTS'];
        if (output != null) {
          final render = tester.renderObject<RenderRepaintBoundary>(find.byKey(boundary));
          await tester.runAsync(() async {
            final image = await render.toImage(pixelRatio: 1);
            final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
            await File(
              p.join(output, 'trust-desktop-$mode-${brightness.name}.png'),
            ).writeAsBytes(bytes.buffer.asUint8List());
            image.dispose();
          });
        }
      }
    });
  }
}
