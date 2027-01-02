// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:front_porch_ai/ui/chat_components/bubbles/message_bubble.dart';
import 'package:front_porch_ai/services/group_turn_manager.dart';
import 'package:flutter/widgets.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/pages/chat_page.dart';

import 'package:front_porch_ai/ui/widgets/styled_text_controller.dart';

import '../golden/support/golden_app.dart';
import '../golden/support/fakes.dart';
import '../golden/support/fakes_services.dart';

class _Lanes extends FakeLLMProvider {
  @override
  bool get composerConnectionReady => true;
}

class _Chat extends ChatService {
  _Chat(super.kobold, super.personas, super.storage, super.worlds);
  void refresh() => notifyListeners();
}

void main() {
  testWidgets(
    'typing through a solo stream rebuilds only the changing bubble',
    (tester) async {
      final result = await _streamWhileTyping(tester, group: false);
      expect(result.rebuilt, equals({99}));
      expect(result.reused, isTrue);
    },
  );
  testWidgets('typing through a group stream keeps the other bubbles mounted', (
    tester,
  ) async {
    final result = await _streamWhileTyping(tester, group: true);
    expect(result.rebuilt, equals({99}));
    expect(result.reused, isTrue);
  });
}

Future<({Set<int> rebuilt, bool reused})> _streamWhileTyping(
  WidgetTester t, {
  required bool group,
}) async {
  SharedPreferences.setMockInitialValues({});
  final root = Directory.systemTemp.createTempSync('chat-stream-');
  final db = AppDatabase.forTesting(sameIsolate: true);
  final storage = StorageService.sandbox(root.path);
  final repo = CharacterRepository(db, storage);
  final personas = UserPersonaService(db);
  final worlds = WorldRepository(storage, db);
  final chat = _Chat(KoboldService(storage), personas, storage, worlds)
    ..setDatabase(db)
    ..setCharacterRepository(repo);
  final session = chat.sessionStore.voiceSession;
  final p = chat.turnEngine.progress;
  session.activeCharacter = CharacterCard(
    name: 'Wren',
    dbId: 'w',
    imagePath: '${root.path}/wren.png',
  );
  session.currentSessionId = 'test';

  addTearDown(() => root.deleteSync(recursive: true));
  addTearDown(db.close);
  addTearDown(chat.dispose);
  if (group) {
    session.groupManager = GroupTurnManager()
      ..enterGroup(GroupChat(id: 'g', name: 'Crew'), [
        session.activeCharacter!,
        CharacterCard(name: 'Jo', dbId: 'j'),
      ]);
  }
  session.messages.addAll(
    List.generate(
      100,
      (i) => ChatMessage(
        sender: i.isOdd ? 'Wren' : 'You',
        isUser: i.isEven,
        text: 'Line $i.',
      ),
    ),
  );
  p.isGenerating = true;
  p.generationPhase = GenerationPhase.generating;
  p.maxTokens = 200;
  await pumpGolden(
    t,
    MultiProvider(
      providers: [
        Provider<AppDatabase>.value(value: db),
        ChangeNotifierProvider<StorageService>.value(value: storage),
        ChangeNotifierProvider<ChatService>.value(value: chat),
        ChangeNotifierProvider<UserPersonaService>.value(value: personas),
        ChangeNotifierProvider<CharacterRepository>.value(value: repo),
        ChangeNotifierProvider<WorldRepository>.value(value: worlds),
        ChangeNotifierProvider<TtsService>.value(value: FakeTtsService()),
        ChangeNotifierProvider<SttService>.value(value: FakeSttService()),
        ChangeNotifierProvider<ExpressionClassifierService>.value(
          value: ExpressionClassifierService(storage),
        ),
        ChangeNotifierProvider<ImageGenService>.value(
          value: FakeImageGenService(),
        ),
        ChangeNotifierProvider<LLMProvider>.value(value: _Lanes()),
        ChangeNotifierProvider<OpenRouterService>.value(
          value: OpenRouterService(),
        ),
      ],
      child: const ChatPage(),
    ),
    brightness: Brightness.dark,
    surface: const Size(1440, 900),
    settle: false,
  );
  await t.pump(const Duration(milliseconds: 400));
  final field = find.byWidgetPredicate(
    (w) => w is EditableText && w.controller is StyledTextController,
  );
  await t.showKeyboard(field);
  await t.pump();
  Map<int, MessageBubble> bubbles() => {
    for (final b in t.widgetList<MessageBubble>(
      find.byType(MessageBubble, skipOffstage: false),
    ))
      b.index: b,
  };
  final before = bubbles();
  expect(before.length, greaterThan(3));
  final changed = <int>{};
  final previous = debugOnRebuildDirtyWidget;
  debugOnRebuildDirtyWidget = (e, dirty) {
    previous?.call(e, dirty);
    if (e.widget case MessageBubble b) changed.add(b.index);
  };
  try {
    session.messages.last.text += ' Harbor';
    t.testTextInput.enterText('still typing');
    p.notifyStreamListeners();
    await t.pump(const Duration(milliseconds: 40));
  } finally {
    debugOnRebuildDirtyWidget = previous;
  }
  expect(t.widget<EditableText>(field).controller.text, 'still typing');
  expect(find.textContaining('Harbor', findRichText: true), findsWidgets);
  final untouched = bubbles();
  // A continuation can target a reply earlier than the last item.
  session.messages[97].text += ' Lighthouse';
  p.notifyStreamListeners();
  await t.pump(const Duration(milliseconds: 40));
  expect(
    find.textContaining('Lighthouse', findRichText: true, skipOffstage: false),
    findsWidgets,
  );
  p.cancelStreamNotifyThrottle();
  p.isGenerating = false;
  chat.refresh();
  await t.pump();
  final settled = bubbles();
  expect(identical(untouched[96], settled[96]), isFalse);
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 1));
  return (rebuilt: changed, reused: identical(before[96], untouched[96]));
}
