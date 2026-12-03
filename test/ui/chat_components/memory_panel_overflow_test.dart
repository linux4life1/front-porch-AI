// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/services/embedding_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/ui/chat_components/sidebar/journal_memory/memory_panel.dart';

import '../../golden/support/creator_test_support.dart';
import '../../golden/support/fakes.dart';

class _FakeEmb extends ChangeNotifier implements EmbeddingService {
  @override
  bool get isAvailable => true;
  @override
  bool get isSettingUp => false;
  @override
  double get setupProgress => -1;
  @override
  String? get setupError => null;
  @override
  bool get modelOnDisk => true;
  @override
  String? get lastEngineError => null;
  @override
  String get setupStatus => '';
  @override
  void ensureReady() {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoDownloadEmb extends EmbeddingService {
  _NoDownloadEmb(super.storage);

  int starts = 0;

  @override
  Future<bool> runSetup() async {
    starts++;
    notifyListeners();
    return false;
  }

  @override
  Future<void> checkAvailability() async {
    starts++;
    notifyListeners();
  }
}

Future<void> _pumpPanel(WidgetTester tester, {required double width}) async {
  SharedPreferences.setMockInitialValues({});
  final storage = StorageService();
  addTearDown(storage.dispose);
  await storage.memorySettings.setRagEnabled(true);
  final chat = FakeChatService();
  addTearDown(chat.dispose);
  final emb = _FakeEmb();
  addTearDown(emb.dispose);

  tester.view.physicalSize = Size(width + 40, 600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<StorageService>.value(value: storage),
        ChangeNotifierProvider<EmbeddingService>.value(value: emb),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: width,
            child: SingleChildScrollView(child: MemoryPanel(chatService: chat)),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  setupPathProviderMock();

  for (final width in [225.4, 200.0, 180.0]) {
    testWidgets('MemoryPanel controls do not overflow at $width', (tester) async {
      await _pumpPanel(tester, width: width);
      expect(tester.takeException(), isNull);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Sources'), findsOneWidget);
      expect(find.text('Data Bank'), findsOneWidget);
    });
  }

  testWidgets('opening MemoryPanel with RAG on starts setup after the build', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    addTearDown(storage.dispose);
    await storage.memorySettings.setRagEnabled(true);
    final chat = FakeChatService();
    addTearDown(chat.dispose);
    final emb = _NoDownloadEmb(storage);
    addTearDown(emb.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<StorageService>.value(value: storage),
          ChangeNotifierProvider<EmbeddingService>.value(value: emb),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: MemoryPanel(chatService: chat)),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);

    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(emb.starts, 1);
  });
}
