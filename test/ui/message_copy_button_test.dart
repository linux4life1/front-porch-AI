// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Copy message (#843): one tap puts the raw swipe text on the clipboard,
// empty bubbles hide the control, and generation does not disable it.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/models/chat_message.dart';
import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/services/chat_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/tts_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';
import 'package:front_porch_ai/ui/chat_components/bubbles/message_bubble.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

import '../golden/support/creator_test_support.dart';
import '../golden/support/fakes.dart';

Widget _bubbleTree({
  required ChatMessage message,
  required FakeChatService chat,
  CharacterCard? character,
}) {
  SharedPreferences.setMockInitialValues({});
  final storage = StorageService();
  addTearDown(storage.dispose);
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<StorageService>.value(value: storage),
      ChangeNotifierProvider<TtsService>.value(value: FakeTtsService()),
      ChangeNotifierProvider<ChatService>.value(value: chat),
      ChangeNotifierProvider<UserPersonaService>.value(
        value: FakeUserPersonaService(),
      ),
    ],
    child: MaterialApp(
      theme: AppTheme.build(brightness: Brightness.dark),
      home: Scaffold(
        body: MessageBubble(
          message: message,
          index: 1,
          character: character,
          chatService: chat,
        ),
      ),
    ),
  );
}

void main() {
  setupPathProviderMock();

  late String? clipboard;
  setUp(() {
    clipboard = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard = (call.arguments as Map)['text'] as String?;
            return null;
          }
          if (call.method == 'Clipboard.getData') {
            return <String, dynamic>{'text': clipboard};
          }
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets(
    'Copy puts raw user and AI text on the clipboard and shows a check',
    (tester) async {
      const raw = 'She said "stay" — *quietly*.';
      final user = ChatMessage(text: raw, sender: 'User', isUser: true);
      final userChat = FakeChatService(messages: [user]);
      addTearDown(userChat.dispose);

      await tester.pumpWidget(_bubbleTree(message: user, chat: userChat));
      expect(find.byTooltip('Copy message'), findsOneWidget);
      expect(find.byTooltip('Edit message'), findsOneWidget);

      await tester.tap(find.byKey(const Key('copy-message')));
      await tester.pump();
      expect(clipboard, raw);
      expect(find.byTooltip('Copied'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1400));
      expect(find.byTooltip('Copy message'), findsOneWidget);
      expect(find.byIcon(Icons.content_copy), findsOneWidget);

      final character = CharacterCard(name: 'Aria Vale');
      final ai = ChatMessage(
        text: '"The lamp at the cape never goes dark," she said.',
        sender: 'Aria Vale',
        isUser: false,
      );
      final aiChat = FakeChatService(
        activeCharacter: character,
        messages: [ai],
      );
      addTearDown(aiChat.dispose);
      clipboard = null;
      await tester.pumpWidget(
        _bubbleTree(message: ai, chat: aiChat, character: character),
      );
      await tester.tap(find.byKey(const Key('copy-message')));
      await tester.pump();
      expect(clipboard, '"The lamp at the cape never goes dark," she said.');
      expect(find.byTooltip('Copied'), findsOneWidget);
    },
  );

  testWidgets(
    'Copy hides on empty or image-only text and stays usable while generating',
    (tester) async {
      final empty = ChatMessage(text: '   ', sender: 'User', isUser: true);
      final emptyChat = FakeChatService(messages: [empty]);
      addTearDown(emptyChat.dispose);
      await tester.pumpWidget(_bubbleTree(message: empty, chat: emptyChat));
      expect(find.byTooltip('Copy message'), findsNothing);
      expect(find.byKey(const Key('copy-message')), findsNothing);
      expect(find.byTooltip('Edit message'), findsOneWidget);

      final imageOnly = ChatMessage(
        text: '',
        sender: 'Aria Vale',
        isUser: false,
        metadata: {'is_generated_image': true},
      );
      final imageChat = FakeChatService(messages: [imageOnly]);
      addTearDown(imageChat.dispose);
      await tester.pumpWidget(_bubbleTree(message: imageOnly, chat: imageChat));
      expect(find.byTooltip('Copy message'), findsNothing);
      expect(find.byKey(const Key('copy-message')), findsNothing);

      const live = 'Still streaming *this* line.';
      final generating = ChatMessage(
        text: live,
        sender: 'Aria Vale',
        isUser: false,
      );
      final busyChat = FakeChatService(
        isGenerating: true,
        messages: [generating],
      );
      addTearDown(busyChat.dispose);
      clipboard = null;
      await tester.pumpWidget(_bubbleTree(message: generating, chat: busyChat));
      expect(find.byTooltip('Copy message'), findsOneWidget);
      await tester.tap(find.byKey(const Key('copy-message')));
      await tester.pump();
      expect(clipboard, live);
      expect(find.byTooltip('Copied'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget);
    },
  );
}
