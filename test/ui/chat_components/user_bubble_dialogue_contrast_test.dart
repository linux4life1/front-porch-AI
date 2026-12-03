// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Front Porch AI is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/chat_components/bubbles/message_bubble.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/theme/appearance_options.dart';
import 'package:front_porch_ai/ui/theme/chat_colors.dart';
import 'package:front_porch_ai/utils/utils.dart';
import 'package:provider/provider.dart';

import '../../golden/support/creator_test_support.dart';
import '../../golden/support/fakes.dart';

const _emerald = Color(0xFF10B981);
const _darkInk = Color(0xFF1F1F1F);
const _quote = '"They\'re amazing,"';

Color _quoteColor(WidgetTester tester, String quote) {
  Color? found;
  for (final text in tester.widgetList<Text>(find.byType(Text))) {
    final root = text.textSpan;
    if (root == null) continue;
    root.visitChildren((span) {
      if (span is TextSpan && span.text == quote) {
        found = span.style?.color;
        return false;
      }
      return true;
    });
    if (found != null) break;
  }
  expect(found, isNotNull, reason: 'the quote $quote was not rendered');
  return found!;
}

Future<StorageService> _pump(WidgetTester tester, {required bool isUser, Color? dialogue}) async {
  final storage = (await tester.runAsync(makeGoldenStorage))!;
  addTearDown(storage.dispose);
  await tester.runAsync(() async {
    await storage.uiSettings.setIsDark(false);
    await storage.uiSettings.setGlobalUserBubbleColor(_emerald);
    await storage.uiSettings.setGlobalUserTextColor(_darkInk);
    if (dialogue != null) {
      await storage.uiSettings.setGlobalDialogueColor(dialogue);
    }
  });
  final msg = ChatMessage(
    text: 'I sit down. $_quote I say, smiling.',
    sender: isUser ? 'User' : 'Carmen',
    isUser: isUser,
  );
  final chat = FakeChatService(messages: [msg]);
  addTearDown(chat.dispose);
  final tts = FakeTtsService();
  addTearDown(tts.dispose);
  await tester.binding.setSurfaceSize(const Size(900, 400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: MultiProvider(
          providers: [
            ChangeNotifierProvider<StorageService>.value(value: storage),
            ChangeNotifierProvider<TtsService>.value(value: tts),
            ChangeNotifierProvider<ChatService>.value(value: chat),
            ChangeNotifierProvider<UserPersonaService>.value(value: FakeUserPersonaService()),
          ],
          child: MessageBubble(
            message: msg,
            index: 0,
            character: CharacterCard(name: 'Carmen'),
            chatService: chat,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return storage;
}

void main() {
  setupPathProviderMock();

  testWidgets('default dialogue tint is re-tinted to read on a green '
      'user bubble', (tester) async {
    await _pump(tester, isUser: true);
    final color = _quoteColor(tester, _quote);
    expect(
      contrastRatio(color, _emerald),
      greaterThanOrEqualTo(kMinUserDialogueContrast),
      reason:
          'the default orange quote on the green bubble measured '
          '${contrastRatio(AppColors.dialogueLight, _emerald).toStringAsFixed(2)}:1; '
          'the drawn quote must reach $kMinUserDialogueContrast:1',
    );
    expect(color.computeLuminance(), lessThan(AppColors.dialogueLight.computeLuminance()));
    final name = tester.widget<Text>(find.text('User'));
    expect(name.style?.color, color);
  });

  testWidgets('a dialogue colour the user picked is kept as is', (tester) async {
    const picked = Color(0xFFE65100);
    await _pump(tester, isUser: true, dialogue: picked);
    expect(_quoteColor(tester, _quote), picked);
  });

  testWidgets("the character's bubble keeps the default dialogue tint", (tester) async {
    await _pump(tester, isUser: false);
    expect(_quoteColor(tester, _quote), AppColors.dialogueLight);
  });

  testWidgets('a Director note reads on the light page under a chat theme '
      'with white AI text', (tester) async {
    final storage = (await tester.runAsync(makeGoldenStorage))!;
    addTearDown(storage.dispose);
    await tester.runAsync(() async {
      await storage.uiSettings.setIsDark(false);
      await storage.uiSettings.setGlobalAiTextColor(Colors.white);
    });
    final msg = ChatMessage(
      text: 'The rain picks up. $_quote',
      sender: 'Director',
      isUser: false,
      characterId: '__director__',
    );
    final chat = FakeChatService(messages: [msg]);
    addTearDown(chat.dispose);
    final tts = FakeTtsService();
    addTearDown(tts.dispose);
    await tester.binding.setSurfaceSize(const Size(900, 400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MultiProvider(
            providers: [
              ChangeNotifierProvider<StorageService>.value(value: storage),
              ChangeNotifierProvider<TtsService>.value(value: tts),
              ChangeNotifierProvider<ChatService>.value(value: chat),
              ChangeNotifierProvider<UserPersonaService>.value(value: FakeUserPersonaService()),
            ],
            child: MessageBubble(
              message: msg,
              index: 0,
              character: CharacterCard(name: 'Carmen'),
              chatService: chat,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final ctx = tester.element(find.byType(MessageBubble));
    final ground = Color.alphaBlend(
      ChatColors.directorOf(ctx).withValues(alpha: 0.12 * storage.uiSettings.bubbleOpacity),
      Theme.of(ctx).scaffoldBackgroundColor,
    );
    Color? body;
    for (final text in tester.widgetList<Text>(find.byType(Text))) {
      text.textSpan?.visitChildren((span) {
        if (span is TextSpan && span.text == 'The rain picks up. ') {
          body = span.style?.color;
          return false;
        }
        return true;
      });
      if (body != null) break;
    }
    expect(body, isNotNull, reason: 'the note body was not rendered');
    for (final ink in [body!, _quoteColor(tester, _quote)]) {
      expect(contrastRatio(ink, ground), greaterThanOrEqualTo(4.5));
    }
  });

  testWidgets('turning the ambient scene on repaints the bubble see-through, '
      'and a stored opacity holds', (tester) async {
    final storage = await _pump(tester, isUser: true);
    double fillAlpha() {
      final fills = tester
          .widgetList<Container>(find.descendant(of: find.byType(MessageBubble), matching: find.byType(Container)))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .map((d) => d.color)
          .whereType<Color>()
          .where((c) => c.withValues(alpha: 1) == _emerald)
          .toList();
      expect(fills, hasLength(1), reason: 'one emerald bubble fill');
      return fills.single.a;
    }

    expect(fillAlpha(), 1.0);
    await tester.runAsync(() => storage.appearance.setAmbientScene(AmbientScene.effects));
    await tester.pump();
    expect(fillAlpha(), closeTo(0.25, 0.002));

    await tester.runAsync(() => storage.uiSettings.setBubbleOpacity(0.9));
    await tester.pump();
    expect(fillAlpha(), closeTo(0.9, 0.002));
  });
}
