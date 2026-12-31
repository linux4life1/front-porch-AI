// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:front_porch_ai/services/chat/doors/edits/slop_reroll.dart';
import 'package:front_porch_ai/services/story/story.dart';
import 'package:front_porch_ai/services/web/routes/story_studio_routes.dart';
import 'package:front_porch_ai/ui/pages/chat_page.input_actions.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';

import 'golden/support/fakes.dart';

void main() {
  test('stories opt into Slop Check independently and keep that choice across reload', () {
    final old = StoryProject.fromJson({});
    expect(old.toJson()['slop_check'], false);
    final enabled = StoryProject.fromJson({...old.toJson(), 'slop_check': true});
    expect(enabled.toJson()['slop_check'], true);
    expect(old.toJson()['slop_check'], false);
  });

  test('editor and host agree on offsets around speech, script labels, emoji and Unicode', () async {
    const text = '🌊 “A shiver ran down her spine.”\r\nA shiver ran down her spine. It wasn’t fear. It was something else entirely.';
    final findings = SlopCheck().scan(text);
    expect(findings.map((f) => f.label), ['Stock reaction', 'Familiar reversal']);
    expect(findings.first.start, text.lastIndexOf('A shiver'));
    expect(text.substring(findings.last.start, findings.last.end), 'It wasn’t fear. It was something else entirely');
    Future<shelf.Response> post(Object input) =>
        WebStoryStudioRoutes.slopCheck(shelf.Request('POST', Uri.parse('http://localhost/api/stories/slop-check'), body: jsonEncode(input)));
    final response = await post({'text': text});
    expect(response.statusCode, 200);
    expect(jsonDecode(await response.readAsString())['findings'], findings.map((f) => f.toJson(text)).toList());
    expect(
      (await post({
        'text': text,
        'history': [false],
      })).statusCode,
      400,
    );
    final script = SlopCheck(script: true);
    const lines = 'MARA: A shiver ran down her spine.\nJOSS: Only time would tell.\nNARRATOR: A shiver ran down her spine.';
    expect(script.scan(lines).single.start, lines.lastIndexOf('A shiver'));
    expect(script.preview(lines, [ProseEdit(find: 'A shiver ran down her spine', replace: 'She ran')]), isNull);
    expect(script.scan('MARA: I smirked. He smirked. They smirked.'), isEmpty);
  });

  test('recent narration is bounded, respects genre and names and excludes the current and future beats', () {
    final p = StoryProject(
      acts: [StoryAct(number: 1), StoryAct(number: 2)],
      scenes: {
        0: [StoryScene(number: 1)],
        1: [StoryScene(number: 2)],
      },
      beats: {
        '0-0': [StoryBeat(number: 1)],
        '1-0': List.generate(3, (i) => StoryBeat(number: i + 1)),
      },
      prose: {
        '0-0-0': BeatProse(final_: 'Joss smirked. "He nodded. She nodded."'),
        '1-0-0': BeatProse(final_: 'Mara smirks.'),
        '1-0-1': BeatProse(final_: 'He nodded. He nodded.'),
        '1-0-2': BeatProse(final_: 'Joss chuckled. Mara chuckled.'),
      },
      cast: [StoryCastMember(name: 'Marigold')],
    );
    final check = SlopCheck.forBeat(p, 1, 0, 1);
    expect(check.guidance, contains('smirking'));
    expect(check.guidance, isNot(contains('nodding')));
    expect(check.guidance, isNot(contains('chuckling')));
    expect(check.scan('Joss was smirking.').single.label, 'Repeated gesture');
    expect(check.scan('Marigold. Marigold. Marigold.'), isEmpty);
    expect(check.scan('Evergreen. Evergreen. Evergreen.').single.label, 'Repeated word');
    const line = 'A tapestry of stars rose in a symphony of silver.';
    expect(check.scan(line).single.label, 'Layered imagery');
    p.style.genre = 'Gothic fantasy';
    expect(SlopCheck.forBeat(p, 1, 0, 1).scan(line), isEmpty);
    expect(SlopCheck(history: [...List.filled(8, 'Plain.'), 'She smirked. He smirked.']).guidance, isEmpty);
    expect(SlopCheck(history: ['“${'smirked ' * 1200}”']).guidance, isEmpty);
  });

  test('notes and suggested edits are limited to marked narration and preserve delivery', () {
    const line = 'A shiver ran down her spine. “Stay.”';
    final original = BeatProse(final_: line, dialogue: {0: const StoryDialogue('Mara', 'whisper')});
    final check = SlopCheck();
    expect(check.notes(line), contains('A shiver ran down her spine'));
    expect(check.notes(line), isNot(contains('Stay')));
    String? preview(String find, String replace) => check.preview(line, [ProseEdit(find: find, replace: replace)]);
    expect(preview(line, 'She ran.'), isNull);
    expect(preview('Stay', 'Leave'), isNull);
    expect(preview('A shiver ran down her spine', '[[voice:1:happy]]“Go”'), isNull);
    expect(preview('A shiver ran down her spine', 'Only time would tell'), isNull);
    final safe = preview('A shiver ran down her spine', 'She latched the gate');
    expect(safe, 'She latched the gate. “Stay.”');
    expect(original.final_, line);
    original.final_ = safe;
    expect(original.dialogue[0]?.style, 'whisper');
    expect(check.scan("He released a breath he didn't know he was holding.").single.label, 'Stock relief');
    expect(check.scan('And for the first time in years, she felt truly alive.').single.label, 'Familiar ending');
    expect(check.scan('Only time would tell. ' * 100), hasLength(8));
  });

  test('a contraction inside quoted speech never exposes the rest of a catchphrase', () {
    final check = SlopCheck();
    expect(check.scan("‘I won’t say only time would tell.’"), isEmpty);
    expect(check.scan("'I won't say only time would tell.'"), isEmpty);
    expect(check.scan('I won’t say only time would tell.').single.label, 'Stock transition');
  });

  test('repeated stock narration informs drafting while dialogue stays private', () {
    const phrase = 'Only time would tell.';
    expect(SlopCheck(history: [phrase, phrase]).guidance, contains('Stock transition'));
    expect(SlopCheck(history: ['“$phrase”', '“$phrase”']).guidance, isEmpty);
  });

  test('reroll replaces only the chosen occurrence on the active swipe, keeping reasoning and dialogue', () {
    const repeated = 'Only time would tell';
    const original = '<think>Only time would tell.</think>  🌊 “Only time would tell.” *Only time would tell. Only time would tell.*  ';
    final m = ChatMessage(sender: 'Mara', text: 'First version', isUser: false)
      ..swipes.add(original)
      ..swipeIndex = 1;
    final range = SlopCheck.forReply([m], 0).last;
    final target = SlopTarget.capture([m], m, m.displayText, range.start, range.end);
    expect(
      target.replace('The tide held the answer'),
      original.replaceRange(original.lastIndexOf(repeated), original.lastIndexOf(repeated) + repeated.length, 'The tide held the answer'),
    );
    expect(m.swipes, ['First version', original]);
    expect(target.prompt, isNot(contains('<think>')));
    expect(() => target.replace('Only time would tell'), throwsA(isA<SlopRerollError>()));
    expect(() => target.replace('Another reply.\nYou: My turn'), throwsA(isA<SlopRerollError>()));
    expect(() => target.replace('<think>do not publish</think>'), throwsA(isA<SlopRerollError>()));
    expect(() => SlopTarget.capture([m], m, m.displayText, 4, 24), throwsA(isA<SlopRerollError>()));
  });

  test('pending reroll expires on a changed speaker, revision, swipe, Continue or deleted reply', () {
    ChatMessage bot(String id) => ChatMessage(sender: 'Mara', characterId: id, text: 'Only time would tell.', isUser: false);
    final m = bot('first');
    final other = bot('second');
    final target = SlopTarget.capture([m], m, m.displayText, 0, 20);
    expect(target.current([m]), isTrue);
    expect(target.current([other]), isFalse);
    expect(target.current([m, other]), isFalse);
    expect(target.current([]), isFalse);
    m.swipes.add(m.text);
    m.swipeIndex = 1;
    expect(target.current([m]), isFalse);
    m.swipeIndex = 0;
    m.text += ' The fog lifted.';
    expect(target.current([m]), isFalse);
    m.text = other.text;
    m.editRevision++;
    expect(target.current([m]), isFalse);
  });

  for (final group in [false, true]) {
    testWidgets('${group ? "Group" : "One-to-one"} check follows active replies and stays read-only', (tester) async {
      ChatMessage bot(String text) => ChatMessage(sender: 'Mara', isUser: false, characterId: group ? 'm' : null, text: text);
      final tip = bot('<think>Only time would tell.</think>*She walks.*');
      final messages = [
        bot('*She smirked.*'),
        ChatMessage(sender: 'You', isUser: true, text: 'smirk smirk'),
        if (group) ChatMessage(sender: 'Mara', isUser: false, characterId: 'other', text: 'smirk smirk'),
        bot('“smirk smirk”'),
        tip,
        ChatMessage(sender: 'Director', isUser: false, characterId: '__director__', text: 'Only time would tell.'),
        bot('Only time would tell.')
          ..metadata = {'is_dream': true}
          ..swipeMetadata = [
            {'is_dream': true},
          ],
      ];
      // The menu remains usable during a turn. The transcript waits for
      // generation to finish before displaying findings.
      final chat = FakeChatService(isGenerating: true);
      addTearDown(chat.dispose);
      var enabled = false;
      Future<void> show() async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, redraw) => Column(
                  children: [
                    ChatManagementMenu(
                      chatService: chat,
                      onImport: () {},
                      onExport: () {},
                      onConvertToGroup: () {},
                      checkingProse: enabled,
                      onToggleSlopCheck: () => redraw(() => enabled = !enabled),
                    ),
                    if (enabled) ChatSlopReview(messages: messages, onClose: () => redraw(() => enabled = false)),
                  ],
                ),
              ),
            ),
          ),
        );
      }

      await show();
      expect(find.text('Latest reply · Mara'), findsNothing);
      expect(find.text('Slop Check'), findsNothing);
      await tester.tap(find.byTooltip('Chat Management'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Slop Check'));
      await tester.pumpAndSettle();
      expect(find.text('No familiar patterns found.'), findsOneWidget);
      tip.text += ' *She smirks.*';
      await show();
      expect(find.text('No familiar patterns found.'), findsOneWidget);
      tip.text += ' *She smirked again.*';
      await show();
      expect(find.textContaining('Repeated gesture', findRichText: true), findsOneWidget);
      tip.swipes.add('*She stops.*');
      tip.swipeIndex = 1;
      await show();
      expect(find.text('No familiar patterns found.'), findsOneWidget);
      tip.swipeIndex = 0;
      messages.removeAt(0);
      await show();
      expect(find.text('No familiar patterns found.'), findsOneWidget);
      tip.text = 'Only time would tell.';
      await show();
      expect(find.textContaining('Stock transition', findRichText: true), findsOneWidget);
      expect(tip.text, 'Only time would tell.');
      messages.remove(tip);
      await show();
      expect(find.text('No familiar patterns found.'), findsOneWidget);
      await tester.tap(find.text('Hide Slop Check'));
      await tester.pumpAndSettle();
      expect(find.byType(ChatSlopReview), findsNothing);
      expect(find.byTooltip('Chat Management'), findsOneWidget);
    });
  }
}
