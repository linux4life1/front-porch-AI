// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sidebar's Boons & Bogies line mounts the same cards the Growth panel
// renders, so a receipt chip there has to seek the transcript the way the
// panel's chips do. The chip is shared code; the wiring is not, and it was
// missing on this line (maintainer, 2026-11-30: "clicking on the message chip
// in the boons/bogeys sidebar element does not scroll you to the message like
// the growth rings do").
//
// Pumps the real ChatRightSidebar with a real ChatService and real rings, so
// it guards every link ChatPage → SidebarBody → CharacterStateGroup → BbLine →
// BoonBogeySection.
//
// Proven red: drop `onJumpToMessage` from any link above and the chips render
// with a null onTap — both cases below fail on "the tap did nothing".

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/embedding_service.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chat/growth_boons_bogies.dart';
import 'package:front_porch_ai/services/chat/growth_store.dart';
import 'package:front_porch_ai/ui/chat_components/sidebar/journal_memory/growth_panel.bb.dart'
    show BoonBogeyCard;
import 'package:front_porch_ai/ui/pages/chat_page.sidebar.dart';

import '../../helpers/chat_db_teardown.dart';

/// RAG's service is a provider the sidebar reads; no embeddings run here.
class _QuietEmbeddings extends EmbeddingService {
  _QuietEmbeddings(super.storage);

  @override
  bool get isAvailable => true;

  @override
  Future<void> ensureReady() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getApplicationDocumentsDirectory') {
          return Directory.systemTemp.createTempSync('fpai_bb_jump_').path;
        }
        return null;
      });

  late AppDatabase db;
  late StorageService storage;
  late ChatService chat;
  late CharacterRepository library;
  late String ownerId;

  /// Porch Life allows the feature and this chat's own switch is on, so the
  /// line and its rings are in the tree (both Porch Life switches ship off).
  Future<void> boot() async {
    SharedPreferences.setMockInitialValues({'update_auto_check': false});
    // sameIsolate: the widgets await Drift inside the fake-async test zone —
    // a background-isolate DB would deadlock (see forTesting doc).
    db = AppDatabase.forTesting(sameIsolate: true);
    storage = StorageService();
    await storage.initialized;
    await storage.memorySettings.setCharacterEvolutionEnabled(true);
    await storage.memorySettings.setBoonsBogiesEnabled(true);
    library = CharacterRepository(db, storage);
    chat =
        ChatService(
            KoboldService(storage),
            UserPersonaService(db),
            storage,
            WorldRepository(storage, db),
          )
          ..setDatabase(db)
          ..setCharacterRepository(library);
    final host = CharacterCard(
      name: 'Nora',
      firstMessage: 'Evening.',
      imagePath: 'bb-jump-nora.png',
    );
    await library.addCharacter(host);
    await chat.setActiveCharacter(host);
    ownerId = chat.characterIdFor(host);
  }

  /// Rings written straight through the store (cache-blind), then pulled into
  /// the session cache by a real product call the sidebar also goes through.
  Future<void> seedRings() async {
    final sessionId = chat.currentSessionId!;
    final store = GrowthStore(getDb: () => db);
    await store.addRing(
      sessionId: sessionId,
      characterId: ownerId,
      content: 'Plays the same song until it lands',
      category: 'skill',
      metadata: BoonsBogies.boonMetadata(),
      sourcePositions: [1, 4],
    );
    await store.addRing(
      sessionId: sessionId,
      characterId: ownerId,
      content: 'Is very inexperienced in sexual acts',
      category: 'bogey',
      metadata: BoonsBogies.bogeyMetadata(seeded: true),
      sourcePositions: [3],
    );
    final rings = await db.getGrowthRings(sessionId, ownerId);
    await chat.setGrowthRingPinned(rings.first.id, true);
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }

  Future<void> pumpSidebar(WidgetTester tester, List<int> jumps) async {
    tester.view.physicalSize = const Size(900, 4200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<StorageService>.value(value: storage),
          ChangeNotifierProvider<ChatService>.value(value: chat),
          ChangeNotifierProvider<WorldRepository>.value(
            value: WorldRepository(storage, db),
          ),
          ChangeNotifierProvider<EmbeddingService>.value(
            value: _QuietEmbeddings(storage),
          ),
          ChangeNotifierProvider<CharacterRepository>.value(value: library),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: ChatRightSidebar(
              chatService: chat,
              focusedParticipantId: null,
              onFocusParticipant: (_) {},
              sidebarWidth: 900,
              resolveCharImage: File.new,
              draft: TextEditingController(),
              onJumpToMessage: jumps.add,
              onEditCharacter:
                  (card, {ensureRelationshipVisible = false}) async {},
              onAvatarsChanged: () {},
            ),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Finder cardChip(String ringContent, String chipLabel) => find.descendant(
    of: find.byWidgetPredicate(
      (w) => w is BoonBogeyCard && w.ring.content == ringContent,
    ),
    matching: find.text(chipLabel),
  );

  testWidgets('a boon receipt chip in the sidebar seeks the transcript', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await boot();
      await seedRings();
    });
    addTearDown(() => tester.runAsync(() => disposeChatThenCloseDb(chat, db)));
    final jumps = <int>[];
    await pumpSidebar(tester, jumps);

    expect(find.text('Boons & Bogies'), findsOneWidget);
    expect(
      cardChip('Plays the same song until it lands', '#5'),
      findsOneWidget,
      reason: 'receipts count from #1; the boon cites messages 1 and 4',
    );

    await tester.tap(cardChip('Plays the same song until it lands', '#5'));
    await settle(tester);
    expect(jumps, [4]);
  });

  testWidgets('a bogey receipt chip seeks too', (tester) async {
    await tester.runAsync(() async {
      await boot();
      await seedRings();
    });
    addTearDown(() => tester.runAsync(() => disposeChatThenCloseDb(chat, db)));
    final jumps = <int>[];
    await pumpSidebar(tester, jumps);

    expect(
      cardChip('Is very inexperienced in sexual acts', '#4'),
      findsOneWidget,
    );

    await tester.tap(cardChip('Is very inexperienced in sexual acts', '#4'));
    await settle(tester);
    expect(jumps, [3]);
  });
}
