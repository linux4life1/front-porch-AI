// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/chat_components/stage/chat_message_list.dart';
import 'package:front_porch_ai/ui/chat_components/stage/transcript_window.dart';
import 'package:front_porch_ai/ui/pages/chat_page.sidebar.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

import '../golden/support/creator_test_support.dart';
import '../golden/support/fakes.dart';

void main() {
  setupPathProviderMock();

  test('display span follows its message positions across older DB batches and appends', () {
    final window = TranscriptWindow();
    window.apply(previousLength: 0, nextLength: 200, opened: true, prepended: false, nearTop: false);
    window.revealAround(0, 200);
    expect(window.end, 12);
    window.apply(previousLength: 200, nextLength: 1200, opened: false, prepended: true, nearTop: false);
    expect((window.start, window.end), (1000, 1012));
    window.apply(previousLength: 1200, nextLength: 1201, opened: false, prepended: false, nearTop: false);
    expect(window.hasNewer(1201), isTrue);
    expect(window.revealNewer(1201), isTrue);
    expect(window.end, 1036);
    window.revealLatest(1201);
    expect((window.start, window.end), (1177, 1201));
    expect(window.hasNewer(1201), isFalse);
  });

  for (final count in [200, 10000]) {
    testWidgets('old search result in a $count message transcript can page forward and jump to the actual tip', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final lines = List.generate(count, (i) => ChatMessage(text: 'Message ${i + 1}: synthetic transcript line', sender: 'User', isUser: true));
      final storage = StorageService();
      final chat = FakeChatService(messages: lines);
      final tts = FakeTtsService();
      final persona = FakeUserPersonaService();
      final controller = ScrollController();
      final window = TranscriptWindow();
      final anchors = ChatTranscriptAnchors();
      anchors.syncSession('synthetic');
      late StateSetter update;
      addTearDown(storage.dispose);
      addTearDown(chat.dispose);
      addTearDown(tts.dispose);
      addTearDown(persona.dispose);
      addTearDown(controller.dispose);
      var databaseReads = 0;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<StorageService>.value(value: storage),
            ChangeNotifierProvider<ChatService>.value(value: chat),
            ChangeNotifierProvider<TtsService>.value(value: tts),
            ChangeNotifierProvider<UserPersonaService>.value(value: persona),
          ],
          child: MaterialApp(
            theme: AppTheme.build(brightness: Brightness.dark),
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  update = setState;
                  return ChatMessageList(
                    sessionId: 'synthetic',
                    messages: lines,
                    resolveSpeaker: (_) => (null, null),
                    chatService: chat,
                    controller: controller,
                    window: window,
                    bubbleKeyOf: anchors.keyFor,
                    jumpFlash: anchors.jumpFlash,
                    onNeedOlderHistory: () async {
                      databaseReads++;
                    },
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final jumpButton = find.byKey(const ValueKey('jump-to-latest'));
      expect(window.end, count);
      expect(window.length, 24);
      expect(jumpButton, findsNothing);
      unawaited(anchors.jumpTo(0, messages: lines, window: window, controller: controller, update: update, isMounted: () => true, alignment: .5));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(window.end, 12);
      expect(jumpButton, findsOneWidget);
      final scroller = find.byKey(const ValueKey('transcript-listview'));
      final center = tester.getCenter(scroller);
      await tester.sendEventToBinding(PointerScrollEvent(position: center, scrollDelta: const Offset(0, 1800), kind: PointerDeviceKind.mouse));
      await tester.pumpAndSettle();
      expect(window.end, greaterThan(12), reason: 'scrolling beyond the older span must reveal newer cached messages');
      expect(window.end, lessThan(count), reason: 'revealing a page must not mount the full chat');
      expect(jumpButton, findsOneWidget);
      final readsBeforeJump = databaseReads;
      await tester.tap(jumpButton);
      await tester.pumpAndSettle();
      expect(window.end, count);
      expect(window.length, 24);
      expect(anchors.keyOf(lines.last)?.currentContext, isNotNull);
      expect(controller.position.extentAfter, lessThanOrEqualTo(12));
      expect(jumpButton, findsNothing);
      expect(databaseReads, readsBeforeJump, reason: 'the latest tail is already cached');

      // At a position earlier in a span that already ends at the tip, the
      // scrollbar does not need a window replacement; the same pill helps.
      await tester.sendEventToBinding(PointerScrollEvent(position: center, scrollDelta: const Offset(0, -400), kind: PointerDeviceKind.mouse));
      await tester.pumpAndSettle();
      expect(window.end, count);
      expect(jumpButton, findsOneWidget);
      await tester.tap(jumpButton);
      await tester.pumpAndSettle();
      expect(controller.position.extentAfter, lessThanOrEqualTo(12));
      expect(jumpButton, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }
}
