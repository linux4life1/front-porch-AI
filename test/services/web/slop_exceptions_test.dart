// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:provider/provider.dart';
import 'package:front_porch_ai/ui/widgets/slop_review.dart';
import 'package:front_porch_ai/ui/chat_components/bubbles/styled_chat_message.dart';
import 'package:front_porch_ai/services/story/slop_check.dart';
import 'package:front_porch_ai/services/chat/doors/edits/slop_exceptions.dart';
import 'package:front_porch_ai/services/web/facade/chat_facade.dart';
import 'package:front_porch_ai/services/web/facade/chat/message_speech_ref.dart';
import 'package:front_porch_ai/services/web/routes/chat_slop_routes.dart';
import 'package:shelf/shelf.dart' as shelf;

import '../../helpers/reprocess_needs_harness.dart';

class _OfflineModel extends LLMService {
  int calls = 0;
  @override
  bool get isReady => false;
  @override
  String get backendName => "OfflineSlopTest";
  @override
  Stream<String> generateStream(GenerationParams params) async* {
    calls++;
    throw StateError('No model request is needed for intentional phrases.');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupReprocessPathProviderMock();

  test('web intentional phrase route validates live reply, persists, restores and resets on another chat', () async {
    final h = ReprocessHarness();
    addTearDown(h.dispose);
    await h.boot();
    final card = CharacterCard(name: 'Mara', firstMessage: 'Only time would tell. A palpable silence.');
    await h.repo.addCharacter(card);
    await h.chat.setActiveCharacter(card);
    await h.settleTurn();
    final offline = _OfflineModel();
    h.chat.testLlmServiceOverride = offline;
    final session = h.chat.currentSessionId!;
    final row = h.chat.messages.last;
    final ref = messageSpeechRef(session, row)!;
    final text = row.displayText;
    final finding = SlopCheck.forReply(h.chat.messages, h.chat.messages.length - 1).first;
    final facade = ChatFacade(h.chat, h.repo, null, null, null);
    Future<shelf.Response> post(Map<String, Object?> body) =>
        handleSlopException(facade, shelf.Request('POST', Uri.parse('http://localhost/api/chat/slop-exceptions'), body: jsonEncode(body)));
    final mark = {'sessionId': session, 'action': 'mark', 'ref': ref, 'text': text, 'start': finding.start, 'end': finding.end};
    expect((await post({...mark, 'sessionId': 'other'})).statusCode, 409);
    expect((await post({...mark, 'text': 'stale'})).statusCode, 409);
    expect((await post({...mark, 'ref': '$ref-stale'})).statusCode, 409);
    expect((await post({...mark, 'start': finding.start + 1})).statusCode, 409);
    expect(h.chat.slopExceptions, isEmpty);
    expect((await post(mark)).statusCode, 200);
    expect(row.displayText, text);
    expect(offline.calls, 0);
    expect(h.chat.slopExceptions.single.phrase, text.substring(finding.start, finding.end));
    final hostId = h.chat.characterIdFor(card);
    expect(h.chat.slopSpeakerKey(ChatMessage(sender: card.name, isUser: false, text: text)), 'id:$hostId');
    expect(h.chat.slopSpeakerKey(ChatMessage(sender: card.name, isUser: false, text: text, characterId: hostId)), 'id:$hostId');
    expect(h.chat.slopSpeakerKey(ChatMessage(sender: 'Unknown', isUser: false, text: text)), isNull);
    expect(h.chat.slopExceptions.single.speakerKey, 'id:$hostId');
    expect(facade.state()['chatSlopExceptions'], hasLength(1));
    await h.chat.flushPendingSaves();
    await h.chat.startNewChat();
    expect(h.chat.slopExceptions, isEmpty);
    await h.chat.loadSession(session);
    expect(h.chat.slopExceptions, hasLength(1));
    final exception = h.chat.slopExceptions.single;
    expect((await post({'sessionId': session, 'action': 'remove', 'speakerKey': exception.speakerKey, 'phrase': exception.phrase})).statusCode, 200);
    expect(h.chat.slopExceptions, isEmpty);
    expect(h.chat.messages.last.displayText, text);
    final current = h.chat.messages.last;
    final currentFinding = SlopCheck.forReply(h.chat.messages, h.chat.messages.length - 1).first;
    await h.chat.markSlopIntentional(session, current, current.displayText, currentFinding.start, currentFinding.end);
    await h.chat.deleteSession(session);
    expect(SlopExceptionStore(h.storage).read(session), isEmpty);
  });

  testWidgets('native user can mark a highlighted phrase and restore it without a model', (tester) async {
    final h = ReprocessHarness();
    addTearDown(h.dispose);
    await tester.runAsync(() async {
      await h.boot();
      final card = CharacterCard(name: 'Mara', firstMessage: 'Only time would tell.');
      await h.repo.addCharacter(card);
      await h.chat.setActiveCharacter(card);
      await h.settleTurn();
    });
    final offline = _OfflineModel();
    h.chat.testLlmServiceOverride = offline;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ChatService>.value(value: h.chat),
          ChangeNotifierProvider<StorageService>.value(value: h.storage),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Consumer<ChatService>(
                builder: (context, chat, _) => ChatSlopReview(
                  chat: chat,
                  messages: chat.messages,
                  streaming: false,
                  child: StyledChatMessage(text: chat.messages.last.displayText, isUser: false),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    List<TextSpan> marks() => tester
        .widgetList<Text>(find.descendant(of: find.byType(StyledChatMessage), matching: find.byType(Text)))
        .expand((t) => (t.textSpan as TextSpan?)?.children ?? const <InlineSpan>[])
        .whereType<TextSpan>()
        .where((s) => s.style?.decorationStyle == TextDecorationStyle.wavy)
        .toList();
    expect(marks(), hasLength(1));
    (marks().single.recognizer! as TapGestureRecognizer).onTap!();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark as intentional'));
    await tester.pumpAndSettle();
    expect(marks(), isEmpty);
    expect(find.text('Intentional phrases (1)'), findsOneWidget);
    await tester.tap(find.text('Intentional phrases (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove exception'));
    await tester.pumpAndSettle();
    expect(marks(), hasLength(1));
    expect(h.chat.messages.last.displayText, 'Only time would tell.');
    expect(offline.calls, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
